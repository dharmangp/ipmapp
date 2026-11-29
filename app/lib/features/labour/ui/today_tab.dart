import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../../firm/state/session_controller.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../data/labour_repository.dart';
import '../models/labour.dart';
import '../state/labour_providers.dart';
import 'labour_labels.dart';

/// Project + date picker shared by the Today and Plan tabs.
class ProjectDayBar extends ConsumerWidget {
  const ProjectDayBar({super.key, required this.projectId, required this.date, required this.onProject, required this.onDate});

  final String? projectId;
  final DateTime date;
  final ValueChanged<String?> onProject;
  final ValueChanged<DateTime> onDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    final projects = [
      for (final p in (firmId == null ? null : ref.watch(projectsListProvider(firmId)).value) ?? const []) if (p.status.usesSlot) p,
    ];
    return Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      SizedBox(
        width: 260,
        child: DropdownButtonFormField<String>(
          key: const Key('labour.project'),
          isExpanded: true,
          initialValue: projects.any((p) => p.id == projectId) ? projectId : null,
          decoration: InputDecoration(labelText: l10n.punchProject),
          items: [for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name))],
          onChanged: onProject,
        ),
      ),
      IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => onDate(date.subtract(const Duration(days: 1)))),
      Text(DateFormat('EEE d MMM', Localizations.localeOf(context).toLanguageTag()).format(date)),
      IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => onDate(date.add(const Duration(days: 1)))),
    ]);
  }
}

/// Who is at a site on a day: punches and flags, headcount confirmation, corrections, OT approval, crew marking.
class TodayTab extends ConsumerStatefulWidget {
  const TodayTab({super.key, this.initialDate});

  final DateTime? initialDate;

  @override
  ConsumerState<TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends ConsumerState<TodayTab> {
  String? _projectId;
  late DateTime _date = widget.initialDate ?? DateUtils.dateOnly(DateTime.now());

  void _refresh() => refreshLabour(ref);

  Future<void> _correct(BoardRow row) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CorrectSheet(row: row, date: _date, projectId: _projectId!),
    );
    if (ok == true) _refresh();
  }

  Future<void> _confirmHeadcount(BoardPunch p) async {
    final l10n = AppLocalizations.of(context);
    final c = TextEditingController(text: '${p.headcount ?? ''}');
    final n = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.boardConfirmHeadcount),
        content: TextField(key: const Key('headcount.value'), controller: c, keyboardType: TextInputType.number, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.trim())), child: Text(l10n.actionSave)),
        ],
      ),
    );
    if (n == null || !mounted) return;
    await runMaterialsAction(context, () => ref.read(labourRepositoryProvider).confirmHeadcount(p.id, n), after: _refresh);
  }

  Future<void> _crew() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CrewSheet(projectId: _projectId!, date: _date),
    );
    if (ok == true) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final projects = [for (final p in ref.watch(projectsListProvider(firmId)).value ?? const []) if (p.status.usesSlot) p];
    _projectId ??= projects.firstOrNull?.id;
    final canMark = ref.watch(myPermissionProvider('attendance.mark')).value ?? false;
    final canCorrect = ref.watch(myPermissionProvider('attendance.correct')).value ?? false;
    final isAdmin = ref.watch(sessionControllerProvider).activeFirm?.roles.contains(AppRole.admin) ?? false;
    final time = DateFormat('h:mm a', Localizations.localeOf(context).toLanguageTag());
    final error = Theme.of(context).colorScheme.error;

    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      ProjectDayBar(
        projectId: _projectId,
        date: _date,
        onProject: (v) => setState(() => _projectId = v),
        onDate: (d) => setState(() => _date = d),
      ),
      if (canMark && _projectId != null)
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            key: const Key('today.crew'),
            onPressed: _crew,
            icon: const Icon(Icons.groups_outlined),
            label: Text(l10n.boardMarkCrew),
          ),
        ),
      if (_projectId != null)
        asyncBody(context, ref.watch(boardProvider((_projectId!, _date))), (rows) {
          if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.boardEmpty));
          return Column(children: [
            for (final r in rows)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(r.name, style: Theme.of(context).textTheme.titleMedium)),
                      if (r.day != null) Chip(label: Text(dayTypeLabel(l10n, r.day!.dayType))),
                    ]),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      if (r.planned) Chip(label: Text(l10n.boardPlanned)),
                      for (final p in r.punches) ...[
                        Chip(label: Text('${p.kind == PunchKind.punchIn ? l10n.punchIn : l10n.punchOut} ${time.format(p.at)}'
                            '${p.crew ? ' · ${l10n.boardCrew}' : ''}')),
                        if (p.offSite) Chip(label: Text(l10n.boardOffSite(p.distanceM ?? 0), style: TextStyle(color: error))),
                        if (p.wrongSite) Chip(label: Text(l10n.boardWrongSite, style: TextStyle(color: error))),
                        if (p.noFix) Chip(label: Text(l10n.boardNoFix)),
                        if (p.headcount != null)
                          ActionChip(
                            key: Key('board.headcount.${p.id}'),
                            label: Text(p.headcountConfirmed == null
                                ? l10n.boardHeadcount(p.headcount!)
                                : l10n.boardHeadcountConfirmed(p.headcount!, p.headcountConfirmed!)),
                            onPressed: canMark ? () => _confirmHeadcount(p) : null,
                          ),
                      ],
                      if (r.day?.flagged ?? false) Chip(label: Text(l10n.boardFlagged, style: TextStyle(color: error))),
                      if ((r.day?.otHours ?? 0) > 0)
                        Chip(label: Text(r.day!.otApproved ? l10n.boardOtApproved(r.day!.otHours!) : l10n.boardOtPending(r.day!.otHours!))),
                    ]),
                    Wrap(spacing: 8, children: [
                      if (canCorrect)
                        TextButton(key: Key('board.correct.${r.key}'), onPressed: () => _correct(r), child: Text(l10n.boardCorrect)),
                      if (canCorrect && r.day != null && (r.day!.otHours ?? 0) > 0 && !r.day!.otApproved)
                        TextButton(
                          key: Key('board.ot.${r.key}'),
                          onPressed: () => runMaterialsAction(context,
                              () => ref.read(labourRepositoryProvider).approveOt(r.day!.id, true), after: _refresh),
                          child: Text(l10n.boardApproveOt),
                        ),
                      if (isAdmin && (r.day?.flagged ?? false))
                        TextButton(
                          key: Key('board.clear.${r.key}'),
                          onPressed: () => runMaterialsAction(context,
                              () => ref.read(labourRepositoryProvider).clearAttendanceFlag(r.day!.id), after: _refresh),
                          child: Text(l10n.boardClearFlag),
                        ),
                    ]),
                  ]),
                ),
              ),
          ]);
        }, onRetry: _refresh),
    ]);
  }
}

class _CorrectSheet extends ConsumerStatefulWidget {
  const _CorrectSheet({required this.row, required this.date, required this.projectId});

  final BoardRow row;
  final DateTime date;
  final String projectId;

  @override
  ConsumerState<_CorrectSheet> createState() => _CorrectSheetState();
}

class _CorrectSheetState extends ConsumerState<_CorrectSheet> {
  late AttendanceDayType _type = widget.row.day?.dayType == AttendanceDayType.absent || widget.row.day == null
      ? AttendanceDayType.present
      : widget.row.day!.dayType;
  final _reason = TextEditingController();
  final _ot = TextEditingController(text: '0');

  @override
  void dispose() {
    _reason.dispose();
    _ot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ot = double.tryParse(_ot.text.trim()) ?? -1;
    final ok = _reason.text.trim().isNotEmpty && (_type != AttendanceDayType.presentOt || (ot >= 0 && ot <= 24));
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.boardCorrectTitle(widget.row.name), style: Theme.of(context).textTheme.titleLarge),
        DropdownButtonFormField<AttendanceDayType>(
          key: const Key('correct.type'),
          initialValue: _type,
          items: [for (final t in AttendanceDayType.values) DropdownMenuItem(value: t, child: Text(dayTypeLabel(l10n, t)))],
          onChanged: (v) => setState(() => _type = v ?? _type),
        ),
        if (_type == AttendanceDayType.presentOt)
          TextField(
            key: const Key('correct.ot'),
            controller: _ot,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.boardOtHours),
            onChanged: (_) => setState(() {}),
          ),
        TextField(
          key: const Key('correct.reason'),
          controller: _reason,
          decoration: InputDecoration(labelText: l10n.stockReason),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.actionCancel)),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('correct.save'),
            onPressed: ok
                ? () async {
                    final navigator = Navigator.of(context);
                    final done = await runMaterialsAction(context, () async {
                      await ref.read(labourRepositoryProvider).correctAttendance(
                          widget.row.workerId, widget.row.contractorId, widget.date, _type, _reason.text.trim(),
                          otHours: _type == AttendanceDayType.presentOt ? ot : 0, projectId: widget.projectId);
                      return true;
                    });
                    if (done == true) navigator.pop(true);
                  }
                : null,
            child: Text(l10n.actionSave),
          ),
        ]),
      ]),
    );
  }
}

class _CrewSheet extends ConsumerStatefulWidget {
  const _CrewSheet({required this.projectId, required this.date});

  final String projectId;
  final DateTime date;

  @override
  ConsumerState<_CrewSheet> createState() => _CrewSheetState();
}

class _CrewSheetState extends ConsumerState<_CrewSheet> {
  final _picked = <String>{};
  AttendanceDayType _type = AttendanceDayType.present;
  PickedFile? _photo;
  bool _busy = false;

  Future<void> _save(String firmId) async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final repo = ref.read(labourRepositoryProvider);
    final fix = await ref.read(locationSourceProvider).current();
    if (!mounted) return;
    final n = await runMaterialsAction(context, () async {
      final path = await repo.uploadPunchPhoto(firmId, const Uuid().v4(), 0, _photo!.bytes); // storage paths need a UUID folder
      return repo.markCrewAttendance(widget.projectId, _picked.toList(), widget.date, _type, path, fix?.$1, fix?.$2);
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (n != null) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref)!;
    final workers = [for (final p in ref.watch(peopleProvider(firmId)).value ?? const <Person>[]) if (p is Worker && p.active) p];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.boardMarkCrew, style: Theme.of(context).textTheme.titleLarge),
        DropdownButtonFormField<AttendanceDayType>(
          initialValue: _type,
          items: [for (final t in AttendanceDayType.values) DropdownMenuItem(value: t, child: Text(dayTypeLabel(l10n, t)))],
          onChanged: (v) => setState(() => _type = v ?? _type),
        ),
        Flexible(
          child: ListView(shrinkWrap: true, children: [
            for (final w in workers)
              CheckboxListTile(
                key: Key('crew.worker.${w.id}'),
                value: _picked.contains(w.id),
                title: Text(w.name),
                subtitle: w.trade == null ? null : Text(w.trade!),
                onChanged: (v) => setState(() => v == true ? _picked.add(w.id) : _picked.remove(w.id)),
              ),
          ]),
        ),
        Row(children: [
          OutlinedButton.icon(
            key: const Key('crew.photo'),
            onPressed: () async {
              final p = await ref.read(pickersProvider).photos(camera: true, max: 1);
              if (mounted && p.isNotEmpty) setState(() => _photo = p.first);
            },
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(l10n.boardGroupPhoto),
          ),
          if (_photo != null) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.check_circle, color: Colors.green)),
        ]),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('crew.save'),
          onPressed: !_busy && _photo != null && _picked.isNotEmpty ? () => _save(firmId) : null,
          child: Text(l10n.boardMarkCount(_picked.length)),
        ),
      ]),
    );
  }
}
