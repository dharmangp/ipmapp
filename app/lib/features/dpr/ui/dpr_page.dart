import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/money/quantity.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../../materials/models/stock.dart';
import '../../materials/state/materials_providers.dart' show stockLevelsProvider, refreshStock;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/models/activity.dart';
import '../../projects/models/project.dart';
import '../../projects/state/projects_providers.dart';
import '../../projects/ui/plan/progress_sheet.dart';
import '../../ai/data/ai_repository.dart';
import '../../team/state/team_providers.dart';
import '../data/dpr_repository.dart';
import '../logic/dpr_draft_cache.dart';
import '../logic/dpr_pdf.dart';
import '../models/dpr.dart';
import '../state/dpr_providers.dart';
import 'dpr_labels.dart';

/// One project-day's daily progress report: the six sections in spec order, gathered from other modules,
/// plus the five typed fields and material used.
class DprPage extends ConsumerStatefulWidget {
  const DprPage({super.key, required this.projectId, this.date});

  final String projectId;
  final DateTime? date;

  @override
  ConsumerState<DprPage> createState() => _DprPageState();
}

class _DprPageState extends ConsumerState<DprPage> {
  late DateTime _date = _clamp(widget.date ?? DateTime.now());

  static DateTime _today() => dateOnly(DateTime.now());
  static DateTime _clamp(DateTime d) {
    final day = dateOnly(d);
    return day.isAfter(_today()) ? _today() : day;
  }

  void _go(DateTime d) => setState(() => _date = _clamp(d));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final key = (widget.projectId, _date);
    final value = ref.watch(dprProvider(key));
    final project = ref.watch(projectDetailProvider(widget.projectId)).value;
    final day = DateFormat('EEE d MMM y', Localizations.localeOf(context).toLanguageTag());
    return Scaffold(
      appBar: AppBar(title: Text(project == null ? l10n.dprTitle : '${l10n.dprTitle} · ${project.name}')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(children: [
            IconButton(
              key: const Key('dpr.prev'),
              tooltip: l10n.dprPrevDay,
              onPressed: () => _go(_date.subtract(const Duration(days: 1))),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: TextButton(
                key: const Key('dpr.date'),
                onPressed: () async {
                  final picked = await showDatePicker(
                      context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: _today());
                  if (picked != null) _go(picked);
                },
                child: Text(day.format(_date)),
              ),
            ),
            IconButton(
              key: const Key('dpr.next'),
              tooltip: l10n.dprNextDay,
              onPressed: _date.isBefore(_today()) ? () => _go(_date.add(const Duration(days: 1))) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
        ),
        Expanded(
          child: asyncBody(
            context,
            value,
            (d) => _DprBody(key: ValueKey('${widget.projectId}:${dbDay(_date)}'), dpr: d, project: project),
            onRetry: () => ref.invalidate(dprProvider(key)),
          ),
        ),
      ]),
    );
  }
}

class _DprBody extends ConsumerStatefulWidget {
  const _DprBody({super.key, required this.dpr, required this.project});

  final Dpr dpr;
  final ProjectDetail? project;

  @override
  ConsumerState<_DprBody> createState() => _DprBodyState();
}

class _DprBodyState extends ConsumerState<_DprBody> {
  final _workDone = TextEditingController();
  final _manpower = TextEditingController();
  final _hindrances = TextEditingController();
  final _safety = TextEditingController();
  final _tomorrow = TextEditingController();
  final _weather = TextEditingController();
  final _qty = TextEditingController();
  final _note = TextEditingController();
  String? _itemId;
  bool _busy = false;
  bool _drafting = false;
  bool _savedLocally = false;

  Dpr get d => widget.dpr;
  DprDraftCache get _cache => ref.read(dprDraftCacheProvider);

  @override
  void initState() {
    super.initState();
    _fill(d.fields);
    if (!d.submitted) {
      () async {
        final cached = await _cache.read(d.projectId, d.date);
        if (cached != null && mounted) {
          setState(() {
            _fill(cached);
            _savedLocally = true;
          });
          await _syncCached(cached);
        }
      }();
    }
  }

  /// A draft kept on this phone after an offline save is sent as soon as the DPR opens with a connection.
  /// With still no connection (or any other refusal) it stays on the phone, marked "Saved on this phone".
  Future<void> _syncCached(DprFields cached) async {
    try {
      await ref.read(dprRepositoryProvider).saveDpr(d.projectId, d.date, cached);
      await _cache.clear(d.projectId, d.date);
      if (mounted) setState(() => _savedLocally = false);
    } catch (_) {
      // Keep the phone copy; Save retries.
    }
  }

  void _fill(DprFields f) {
    _workDone.text = f.workDone;
    _manpower.text = f.manpowerNote;
    _hindrances.text = f.hindrances;
    _safety.text = f.safety;
    _tomorrow.text = f.tomorrowNote;
    _weather.text = f.weather;
  }

  DprFields get _fields => DprFields(
        workDone: _workDone.text.trim(),
        manpowerNote: _manpower.text.trim(),
        hindrances: _hindrances.text.trim(),
        safety: _safety.text.trim(),
        tomorrowNote: _tomorrow.text.trim(),
        weather: _weather.text.trim(),
      );

  @override
  void dispose() {
    for (final c in [_workDone, _manpower, _hindrances, _safety, _tomorrow, _weather, _qty, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _refresh() => refreshDpr(ref);

  /// Fills work done and hindrances from an AI draft; nothing is saved until Save.
  Future<void> _aiDraft() async {
    final firmId = ref.read(sessionControllerProvider).activeFirm?.id;
    if (firmId == null) return;
    setState(() => _drafting = true);
    final notes = _workDone.text.trim();
    final draft = await runMaterialsAction(context, () => ref.read(aiRepositoryProvider).draft('dpr', firmId, {
          'project_id': d.projectId,
          'date': dbDay(d.date),
          if (notes.isNotEmpty) 'notes': notes,
        }));
    if (!mounted) return;
    setState(() {
      _drafting = false;
      if (draft != null) {
        _workDone.text = draft['work_done'] as String? ?? _workDone.text;
        _hindrances.text = draft['hindrances'] as String? ?? _hindrances.text;
      }
    });
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Saves the typed fields; with no network they stay on this phone. True when saved to the server.
  Future<bool> _save({bool quiet = false}) async {
    final l10n = AppLocalizations.of(context);
    final fields = _fields;
    setState(() => _busy = true);
    try {
      await ref.read(dprRepositoryProvider).saveDpr(d.projectId, d.date, fields);
      await _cache.clear(d.projectId, d.date);
      if (!mounted) return true;
      setState(() {
        _busy = false;
        _savedLocally = false;
      });
      if (!quiet) _snack(l10n.dprSaved);
      return true;
    } catch (e) {
      final code = appErrorFrom(e);
      if (code == AppErrorCode.network) await _cache.write(d.projectId, d.date, fields);
      if (!mounted) return false;
      setState(() {
        _busy = false;
        if (code == AppErrorCode.network) _savedLocally = true;
      });
      _snack(code == AppErrorCode.network ? l10n.dprSavedOnPhone : appErrorMessage(l10n, code));
      return false;
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.dprSubmitTitle),
        content: Text(l10n.dprSubmitHelp),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionBack)),
          FilledButton(key: const Key('dpr.submit.confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.dprSubmit)),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    if (!await _save(quiet: true) || !mounted) return;
    await runMaterialsAction(context, () => ref.read(dprRepositoryProvider).submitDpr(d.projectId, d.date), after: _refresh);
  }

  Future<void> _recordUse(List<StockLevel> stock) async {
    final l10n = AppLocalizations.of(context);
    final qty = parseQty(_qty.text);
    if (_itemId == null || qty == null || qty <= 0) return;
    final projectName = widget.project?.name ?? '';
    final id = await runMaterialsAction(
      context,
      () => ref.read(dprRepositoryProvider)
          .recordMaterialUse(d.projectId, d.date, _itemId!, qty.toDouble(), _note.text.trim().isEmpty ? null : _note.text.trim()),
      onError: (c) => c == AppErrorCode.insufficientStock ? l10n.errorInsufficientStockAt(projectName) : null,
      after: () {
        _refresh();
        refreshStock(ref);
      },
    );
    if (id != null && mounted) {
      setState(() {
        _qty.clear();
        _note.clear();
        _itemId = null;
      });
    }
  }

  Future<void> _logProgress() async {
    final p = widget.project;
    if (p == null) return;
    final activities = [for (final ph in p.phases) ...ph.topLevel.where((a) => !a.isClosed)];
    final picked = await showModalBottomSheet<Activity>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final a in activities)
            ListTile(key: Key('dpr.activity.${a.id}'), title: Text('${a.code} ${a.name}'), onTap: () => Navigator.pop(ctx, a)),
        ]),
      ),
    );
    if (picked == null || !mounted) return;
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(child: SingleChildScrollView(child: ProgressSheet(project: p, activity: picked))),
    );
    if (changed == true) {
      _refresh();
      refreshProject(ref, p.id);
    }
  }

  Future<void> _pdf() async {
    final l10n = AppLocalizations.of(context);
    final firm = ref.read(sessionControllerProvider).activeFirm?.name ?? '';
    final name = widget.project?.name ?? '';
    final bytes = await dprPdf(l10n, d, name, firm);
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-');
    await ref.read(pickersProvider).saveFile('DPR-$safe-${dbDay(d.date)}.pdf', bytes, 'application/pdf');
  }

  Widget _field(String key, String label, TextEditingController c, bool editable) => editable
      ? Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextField(
            key: Key('dpr.$key'),
            controller: c,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          ),
        )
      : c.text.trim().isEmpty
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('$label: ${c.text.trim()}'),
            );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = d.sections;
    final canWrite = ref.watch(myPermissionProvider('dpr.submit')).value ?? false;
    final approver = ref.watch(myPermissionProvider('approvals.approve')).value ?? false;
    final editable = canWrite && !d.submitted;
    final stock = editable
        ? ref.watch(stockLevelsProvider(StockLocation.project(d.projectId))).value ?? const <StockLevel>[]
        : const <StockLevel>[];
    final when = DateFormat('d MMM y, h:mm a', Localizations.localeOf(context).toLanguageTag());

    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 4),
          child: Text(text, style: theme.textTheme.titleMedium),
        );
    Widget empty() => Text(l10n.dprNothing, style: theme.textTheme.bodySmall);

    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Chip(label: Text(dprStatusLabel(l10n, d.status))),
          if (d.sharedWithClient) Chip(avatar: const Icon(Icons.share_outlined, size: 16), label: Text(l10n.dprShared)),
          if (_savedLocally && !d.submitted) Chip(avatar: const Icon(Icons.phone_android, size: 16), label: Text(l10n.dprSavedOnPhone)),
        ]),
        if (d.submitted && d.submittedByName != null && d.submittedAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l10n.dprSubmittedBy(d.submittedByName!, when.format(d.submittedAt!))),
          ),
        _field('weather', l10n.dprWeather, _weather, editable),

        // 1. Manpower
        heading('1. ${l10n.dprSectionManpower}'),
        Text(l10n.dprPlannedPresent(s.manpower.planned, s.manpower.present), key: const Key('dpr.manpower')),
        for (final r in s.manpower.rows)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(r.name),
            subtitle: Text([
              planKindText(l10n, r.kind),
              if (r.planned) l10n.dprColPlanned,
            ].join(' · ')),
            trailing: Text(r.dayType == null ? l10n.dprNotMarked : dayTypeText(l10n, r.dayType!)),
          ),
        _field('manpowerNote', l10n.dprManpowerNote, _manpower, editable),

        // 2. Work done
        heading('2. ${l10n.dprSectionWork}'),
        if (s.work.isEmpty) empty(),
        for (final w in s.work)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text([if (w.activityCode != null) w.activityCode!, w.activityName].join(' ')),
            subtitle: Text([
              '${w.progressPct}%',
              if (w.status != null) activityStatusText(l10n, w.status!),
              if (w.note != null && w.note!.isNotEmpty) w.note!,
              if (w.author != null) w.author!,
            ].join(' · ')),
            trailing: w.photoCount == 0
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.photo_outlined, size: 16), Text(' ${w.photoCount}')]),
          ),
        if (!d.submitted && widget.project != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('dpr.logProgress'),
              onPressed: _logProgress,
              icon: const Icon(Icons.trending_up),
              label: Text(l10n.dprLogProgress),
            ),
          ),

        _field('workDone', l10n.dprWorkDone, _workDone, editable),

        // 3. Material received and used
        heading('3. ${l10n.dprSectionMaterial}'),
        if (s.received.isEmpty && s.used.isEmpty) empty(),
        for (final r in s.received)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.call_received),
            title: Text(r.item),
            subtitle: Text(l10n.dprReceived),
            trailing: Text(formatQty(r.qty, r.unit)),
          ),
        for (final r in s.used)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.call_made),
            title: Text(r.item),
            subtitle: Text([l10n.dprUsed, if (r.note != null) r.note!].join(' · ')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(formatQty(r.qty, r.unit)),
              if (editable && r.id != null)
                IconButton(
                  key: Key('dpr.use.delete.${r.id}'),
                  tooltip: l10n.actionDelete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => runMaterialsAction(context, () => ref.read(dprRepositoryProvider).deleteMaterialUse(r.id!),
                      after: () {
                    _refresh();
                    refreshStock(ref);
                  }),
                ),
            ]),
          ),
        if (s.transport.isNotEmpty)
          for (final t in s.transport)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text('TM-${t.number.toString().padLeft(4, '0')} · ${t.title}'),
            ),
        if (editable) ...[
          const SizedBox(height: 8),
          Text(l10n.dprRecordUse, style: theme.textTheme.titleSmall),
          DropdownButtonFormField<String>(
            key: const Key('dpr.use.item'),
            initialValue: stock.any((x) => x.itemId == _itemId) ? _itemId : null,
            decoration: InputDecoration(labelText: l10n.dprColItem),
            items: [
              for (final x in stock.where((x) => x.qty > 0))
                DropdownMenuItem(value: x.itemId, child: Text('${x.name} (${formatQty(x.qty, x.unit)})')),
            ],
            onChanged: (v) => setState(() => _itemId = v),
          ),
          Row(children: [
            Expanded(
              child: TextField(
                key: const Key('dpr.use.qty'),
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.dprColQty),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                key: const Key('dpr.use.note'),
                controller: _note,
                decoration: InputDecoration(labelText: l10n.dprColNote),
              ),
            ),
          ]),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('dpr.use.add'),
              onPressed: _itemId == null || (parseQty(_qty.text) ?? 0) <= 0 ? null : () => _recordUse(stock),
              icon: const Icon(Icons.add),
              label: Text(l10n.dprRecordUse),
            ),
          ),
        ],

        // 4. Issues and hindrances
        heading('4. ${l10n.dprSectionIssues}'),
        if (s.issues.isEmpty) empty(),
        for (final i in s.issues)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(i.raisedToday ? '${i.title} (${l10n.dprNewToday})' : i.title),
            subtitle: Text([issueStatusText(l10n, i.status), if (i.owner != null) i.owner!].join(' · ')),
          ),
        _field('hindrances', l10n.dprHindrances, _hindrances, editable),

        // 5. Safety
        heading('5. ${l10n.dprSectionSafety}'),
        if (!editable && _safety.text.trim().isEmpty) empty(),
        _field('safety', l10n.dprSafetyNotes, _safety, editable),

        // 6. Tomorrow's plan
        heading('6. ${l10n.dprSectionTomorrow}'),
        if (s.tomorrow.isEmpty) empty(),
        for (final p in s.tomorrow)
          ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(p.name), subtitle: Text(planKindText(l10n, p.kind))),
        _field('tomorrowNote', l10n.dprTomorrowNote, _tomorrow, editable),

        const SizedBox(height: 24),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (editable) ...[
            TextButton.icon(
              key: const Key('dpr.ai'),
              onPressed: _busy || _drafting ? null : _aiDraft,
              icon: const Icon(Icons.auto_awesome_outlined),
              label: Text(l10n.aiDraft),
            ),
            OutlinedButton(key: const Key('dpr.save'), onPressed: _busy ? null : () => _save(), child: Text(l10n.actionSave)),
            FilledButton(key: const Key('dpr.submit'), onPressed: _busy ? null : _submit, child: Text(l10n.dprSubmit)),
          ],
          if (d.submitted && approver && d.id != null) ...[
            OutlinedButton(
              key: const Key('dpr.reopen'),
              onPressed: () => runMaterialsAction(context, () => ref.read(dprRepositoryProvider).reopenDpr(d.id!), after: _refresh),
              child: Text(l10n.dprReopen),
            ),
            FilterChip(
              key: const Key('dpr.share'),
              label: Text(l10n.dprShareWithClient),
              selected: d.sharedWithClient,
              onSelected: (v) =>
                  runMaterialsAction(context, () => ref.read(dprRepositoryProvider).shareDpr(d.id!, v), after: _refresh),
            ),
          ],
          OutlinedButton.icon(
            key: const Key('dpr.pdf'),
            onPressed: _pdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(l10n.dprPdf),
          ),
          if (widget.project != null)
            TextButton(
              onPressed: () => context.go('/projects/${d.projectId}'),
              child: Text(l10n.dprOpenProject),
            ),
        ]),
      ]),
    );
  }
}
