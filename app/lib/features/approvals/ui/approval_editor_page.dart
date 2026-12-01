import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/launcher.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/date_field.dart';
import '../../../l10n/app_localizations.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../data/approvals_repository.dart';
import '../models/approval.dart';
import '../state/approvals_providers.dart';
import 'approval_labels.dart';

/// The firm's editor for one approval item: details, the current revision's options, Send, earlier revisions with
/// the client's answers, and "Change after approval".
class ApprovalEditorPage extends ConsumerWidget {
  const ApprovalEditorPage({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v = ref.watch(approvalItemProvider(itemId));
    return Scaffold(
      appBar: AppBar(title: Text(v.value?.title ?? l10n.approvalsTitle)),
      body: asyncBody(context, v, (i) => _Body(key: ValueKey('${i.id}:${i.status.db}:${i.revision}'), item: i),
          onRetry: () => ref.invalidate(approvalItemProvider(itemId))),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({super.key, required this.item});

  final ApprovalItem item;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  ApprovalItem get i => widget.item;
  late final _title = TextEditingController(text: i.title);
  late final _room = TextEditingController(text: i.room ?? '');
  late ApprovalCategory _category = i.category;
  late DateTime? _due = i.dueDate;
  late bool _blocks = i.blocksActivities;
  late final Set<String> _acts = {...i.activityIds};

  @override
  void dispose() {
    _title.dispose();
    _room.dispose();
    super.dispose();
  }

  Future<void> _act(Future<void> Function() action) => runMaterialsAction(context, action, after: () => refreshApprovals(ref));

  Future<void> _saveDetails() => _act(() async {
        await ref.read(approvalsRepositoryProvider).upsertApprovalItem(i.projectId, {
          'id': i.id,
          'title': _title.text.trim(),
          'room': _room.text.trim(),
          'category': _category.db,
          'due_date': _due == null ? null : dbDay(_due!),
          'blocks_activities': _blocks,
          'activity_ids': _acts.toList(),
        });
      });

  Future<void> _addOption() async {
    final firmId = activeFirmId(ref)!;
    final r = await showModalBottomSheet<(Map<String, dynamic>, List<PickedFile>)>(
        context: context, isScrollControlled: true, builder: (_) => const _OptionSheet());
    if (r == null || !mounted) return;
    final repo = ref.read(approvalsRepositoryProvider);
    await _act(() async {
      final files = [
        for (final f in r.$2)
          {'path': await repo.uploadOptionFile(firmId, i.projectId, i.id, f.name, f.bytes, f.mime), 'name': f.name, 'mime': f.mime},
      ];
      await repo.addApprovalOption(i.id, {...r.$1, 'files': files});
    });
  }

  Future<void> _change() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final r = await showDialog<(String, int)>(context: context, builder: (_) => const _ChangeDialog());
    if (r == null || !mounted) return;
    final id = await runMaterialsAction(context, () => ref.read(approvalsRepositoryProvider).changeApprovedItem(i.id, r.$1, r.$2),
        after: () => refreshApprovals(ref));
    if (id != null) messenger.showSnackBar(SnackBar(content: Text(l10n.approvalChangeDone)));
  }

  Widget _option(ApprovalOption o, {required bool editable}) {
    final l10n = AppLocalizations.of(context);
    final chosen = o.id == i.approvedOptionId;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (chosen) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.check_circle, size: 18)),
            Expanded(child: Text(o.label, style: Theme.of(context).textTheme.titleSmall)),
            if (editable)
              IconButton(
                key: Key('option.delete.${o.id}'),
                tooltip: l10n.actionDelete,
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _act(() => ref.read(approvalsRepositoryProvider).deleteApprovalOption(o.id)),
              ),
          ]),
          if (o.code != null || o.brand != null) Text([if (o.code != null) o.code!, if (o.brand != null) o.brand!].join(' · ')),
          if (o.priceDiffPaise != null && o.priceDiffPaise != 0)
            Text(l10n.approvalPriceDiff('${o.priceDiffPaise! > 0 ? '+' : '−'}${formatInr(o.priceDiffPaise!.abs())}')),
          if (o.notes != null) Text(o.notes!),
          if (o.files.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final f in o.files)
                ActionChip(
                  avatar: Icon(f.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined, size: 18),
                  label: Text(f.name),
                  onPressed: () async {
                    final url = await ref.read(approvalsRepositoryProvider).fileUrl(f.path);
                    await ref.read(urlLauncherProvider)(Uri.parse(url));
                  },
                ),
            ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final canAuthor = ref.watch(myPermissionProvider('design.approvals')).value ?? false;
    final editable = canAuthor && i.status.editable;
    final activities = [for (final ph in ref.watch(projectDetailProvider(i.projectId)).value?.phases ?? const []) ...ph.topLevel];
    final current = i.optionsFor(i.revision);
    final when = DateFormat('d MMM y, h:mm a', Localizations.localeOf(context).toLanguageTag());

    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Chip(
          avatar: i.locked ? const Icon(Icons.lock, size: 16) : null,
          label: Text(approvalStatusLabel(l10n, i.status)),
        ),
        Chip(label: Text('R${i.revision}')),
        if (i.overdue) Chip(label: Text(l10n.approvalOverdue), backgroundColor: theme.colorScheme.errorContainer),
        if (i.projectName != null) Text(i.projectName!),
      ]),
      if (i.locked && i.lockedAt != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            const Icon(Icons.lock, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text(l10n.approvalApprovedOn(when.format(i.lockedAt!), i.approvedOption?.label ?? ''))),
          ]),
        ),
      const SizedBox(height: 8),
      // Details
      TextField(key: const Key('approval.title'), controller: _title, enabled: editable, decoration: InputDecoration(labelText: l10n.approvalTitle)),
      TextField(key: const Key('approval.room'), controller: _room, enabled: editable, decoration: InputDecoration(labelText: l10n.approvalRoom)),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final c in ApprovalCategory.values)
          ChoiceChip(
            key: Key('approval.cat.${c.db}'),
            label: Text(approvalCategoryLabel(l10n, c)),
            selected: _category == c,
            onSelected: editable ? (_) => setState(() => _category = c) : null,
          ),
      ]),
      if (editable)
        DateField(key: const Key('approval.due'), label: l10n.approvalDue, value: _due, onChanged: (d) => setState(() => _due = d))
      else if (_due != null)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(l10n.approvalDueOn(DateFormat('d MMM y').format(_due!)))),
      SwitchListTile(
        key: const Key('approval.blocks'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.approvalBlocks),
        subtitle: Text(l10n.approvalBlocksHelp),
        value: _blocks,
        onChanged: editable ? (v) => setState(() => _blocks = v) : null,
      ),
      if (activities.isNotEmpty)
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final a in activities)
            FilterChip(
              key: Key('approval.act.${a.id}'),
              label: Text('${a.code} ${a.name}'),
              selected: _acts.contains(a.id),
              onSelected: editable ? (on) => setState(() => on ? _acts.add(a.id) : _acts.remove(a.id)) : null,
            ),
        ]),
      if (editable)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(key: const Key('approval.saveDetails'), onPressed: _saveDetails, child: Text(l10n.approvalSaveDetails)),
        ),
      const Divider(height: 32),
      // Current revision
      Text(l10n.approvalRevision(i.revision), style: theme.textTheme.titleMedium),
      if (current.isEmpty) Text(l10n.approvalNoOptions, style: theme.textTheme.bodySmall),
      for (final o in current) _option(o, editable: editable),
      for (final r in i.responsesFor(i.revision)) _ResponseTile(r: r),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (editable)
          OutlinedButton.icon(
            key: const Key('approval.addOption'),
            onPressed: _addOption,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(l10n.approvalAddOption),
          ),
        if (canAuthor && !i.locked && i.status != ApprovalStatus.pending)
          FilledButton.icon(
            key: const Key('approval.send'),
            onPressed: editable && current.isNotEmpty ? () => _act(() => ref.read(approvalsRepositoryProvider).sendApproval(i.id)) : null,
            icon: const Icon(Icons.send),
            label: Text(l10n.approvalSend),
          ),
        if (canAuthor && i.locked)
          OutlinedButton.icon(
            key: const Key('approval.change'),
            onPressed: _change,
            icon: const Icon(Icons.edit_note),
            label: Text(l10n.approvalChange),
          ),
      ]),
      // Earlier revisions
      for (var rev = i.revision - 1; rev >= 1; rev--) ...[
        const Divider(height: 32),
        Text('R$rev', style: theme.textTheme.titleMedium),
        for (final o in i.optionsFor(rev)) _option(o, editable: false),
        for (final r in i.responsesFor(rev)) _ResponseTile(r: r),
      ],
    ]);
  }
}

class _ResponseTile extends StatelessWidget {
  const _ResponseTile({required this.r});

  final ApprovalResponse r;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final when = DateFormat('d MMM, h:mm a', Localizations.localeOf(context).toLanguageTag());
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(r.kind == ApprovalResponseKind.approved ? Icons.thumb_up_alt_outlined : Icons.feedback_outlined),
      title: Text([approvalResponseLabel(l10n, r.kind), if (r.comment != null) '“${r.comment}”'].join(' · ')),
      subtitle: Text([if (r.byName != null) r.byName!, when.format(r.at)].join(' · ')),
    );
  }
}

/// Label, code, brand, price difference, notes and files; pops (payload without files, picked files).
class _OptionSheet extends ConsumerStatefulWidget {
  const _OptionSheet();

  @override
  ConsumerState<_OptionSheet> createState() => _OptionSheetState();
}

class _OptionSheetState extends ConsumerState<_OptionSheet> {
  final _label = TextEditingController();
  final _code = TextEditingController();
  final _brand = TextEditingController();
  final _price = TextEditingController();
  final _notes = TextEditingController();
  final _files = <PickedFile>[];

  @override
  void dispose() {
    for (final c in [_label, _code, _brand, _price, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  int? get _pricePaise {
    final t = _price.text.trim();
    if (t.isEmpty) return null;
    final neg = t.startsWith('-') || t.startsWith('−');
    final p = rupeesToPaise(t.replaceFirst(RegExp(r'^[-−]'), ''));
    return p == null ? null : (neg ? -p : p);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pickers = ref.read(pickersProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.approvalAddOption, style: Theme.of(context).textTheme.titleLarge),
          TextField(key: const Key('option.label'), controller: _label, decoration: InputDecoration(labelText: l10n.approvalOptionLabel),
              onChanged: (_) => setState(() {})),
          TextField(key: const Key('option.code'), controller: _code, decoration: InputDecoration(labelText: l10n.approvalOptionCode)),
          TextField(key: const Key('option.brand'), controller: _brand, decoration: InputDecoration(labelText: l10n.approvalOptionBrand)),
          TextField(
            key: const Key('option.price'),
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
            decoration: InputDecoration(labelText: l10n.approvalOptionPrice, prefixText: '₹ '),
          ),
          TextField(key: const Key('option.notes'), controller: _notes, decoration: InputDecoration(labelText: l10n.approvalOptionNotes)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in _files) Chip(label: Text(f.name), onDeleted: () => setState(() => _files.remove(f))),
            OutlinedButton.icon(
              key: const Key('option.addPhoto'),
              onPressed: () async {
                final picked = await pickers.photos(max: 6);
                if (mounted) setState(() => _files.addAll(picked));
              },
              icon: const Icon(Icons.photo_outlined),
              label: Text(l10n.approvalAddPhoto),
            ),
            OutlinedButton.icon(
              key: const Key('option.addFile'),
              onPressed: () async {
                final f = await pickers.document();
                if (f != null && mounted) setState(() => _files.add(f));
              },
              icon: const Icon(Icons.attach_file),
              label: Text(l10n.approvalAddFile),
            ),
          ]),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('option.save'),
            onPressed: _label.text.trim().isEmpty || (_price.text.trim().isNotEmpty && _pricePaise == null)
                ? null
                : () => Navigator.pop(context, (
                      {
                        'label': _label.text.trim(),
                        'code': _code.text.trim(),
                        'brand': _brand.text.trim(),
                        'price_diff_paise': _pricePaise,
                        'notes': _notes.text.trim(),
                      },
                      List<PickedFile>.of(_files),
                    )),
            child: Text(l10n.actionSave),
          ),
        ]),
      ),
    );
  }
}

/// Reason and amount for a change after approval; pops (reason, paise).
class _ChangeDialog extends StatefulWidget {
  const _ChangeDialog();

  @override
  State<_ChangeDialog> createState() => _ChangeDialogState();
}

class _ChangeDialogState extends State<_ChangeDialog> {
  final _reason = TextEditingController();
  final _amount = TextEditingController(text: '0');

  @override
  void dispose() {
    _reason.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final paise = rupeesToPaise(_amount.text);
    return AlertDialog(
      title: Text(l10n.approvalChange),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(l10n.approvalChangeHelp),
        TextField(key: const Key('change.reason'), controller: _reason, decoration: InputDecoration(labelText: l10n.approvalChangeReason),
            onChanged: (_) => setState(() {})),
        TextField(
          key: const Key('change.amount'),
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.approvalChangeAmount, prefixText: '₹ '),
          onChanged: (_) => setState(() {}),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('change.confirm'),
          onPressed: _reason.text.trim().isEmpty || paise == null || paise < 0 ? null : () => Navigator.pop(context, (_reason.text.trim(), paise)),
          child: Text(l10n.approvalChangeConfirm),
        ),
      ],
    );
  }
}
