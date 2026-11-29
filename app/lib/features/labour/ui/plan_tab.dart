import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../data/labour_repository.dart';
import '../models/labour.dart';
import '../state/labour_providers.dart';
import 'today_tab.dart' show ProjectDayBar;

/// The daily plan: who goes to which site (default tomorrow), with a banner for double bookings.
class PlanTab extends ConsumerStatefulWidget {
  const PlanTab({super.key, this.initialDate});

  final DateTime? initialDate;

  @override
  ConsumerState<PlanTab> createState() => _PlanTabState();
}

class _PlanTabState extends ConsumerState<PlanTab> {
  String? _projectId;
  late DateTime _date = widget.initialDate ?? DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 1));

  String _places(List<String> names, AppLocalizations l10n) => names.length <= 1
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} ${l10n.planAnd} ${names.last}';

  Future<void> _edit(String firmId, List<PlanEntry> current) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PlanSheet(firmId: firmId, projectId: _projectId!, date: _date, current: current),
    );
    if (ok == true) refreshLabour(ref);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final projects = [for (final p in ref.watch(projectsListProvider(firmId)).value ?? const []) if (p.status.usesSlot) p];
    _projectId ??= projects.firstOrNull?.id;
    final canPlan = ref.watch(myPermissionProvider('plan.manage')).value ?? false;
    final conflicts = ref.watch(planConflictsProvider((firmId, _date))).value ?? const <PlanConflict>[];
    final plan = ref.watch(dayPlanProvider((firmId, _date)));

    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      ProjectDayBar(
        projectId: _projectId,
        date: _date,
        onProject: (v) => setState(() => _projectId = v),
        onDate: (d) => setState(() => _date = d),
      ),
      for (final c in conflicts)
        Card(
          color: Theme.of(context).colorScheme.errorContainer,
          child: ListTile(
            leading: const Icon(Icons.warning_amber_outlined),
            title: Text(l10n.planConflict(c.name, _places(c.projectNames, l10n))),
          ),
        ),
      asyncBody(context, plan, (entries) {
        final here = [for (final e in entries) if (e.projectId == _projectId) e];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (here.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(l10n.planEmpty)),
          for (final e in here)
            ListTile(
              leading: Icon(e.chowkTrade != null ? Icons.groups_outlined : Icons.person_outline),
              title: Text(e.chowkTrade != null ? l10n.planChowk(e.chowkTrade!, e.chowkCount ?? 0) : (e.personName ?? '')),
              subtitle: e.note == null ? null : Text(e.note!),
            ),
          if (canPlan && _projectId != null)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('plan.edit'),
                onPressed: () => _edit(firmId, here),
                icon: const Icon(Icons.edit_calendar_outlined),
                label: Text(l10n.planEdit),
              ),
            ),
        ]);
      }, onRetry: () => refreshLabour(ref)),
    ]);
  }
}

class _PlanSheet extends ConsumerStatefulWidget {
  const _PlanSheet({required this.firmId, required this.projectId, required this.date, required this.current});

  final String firmId;
  final String projectId;
  final DateTime date;
  final List<PlanEntry> current;

  @override
  ConsumerState<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends ConsumerState<_PlanSheet> {
  late final _workers = {for (final e in widget.current) if (e.workerId != null) e.workerId!};
  late final _contractors = {for (final e in widget.current) if (e.contractorId != null) e.contractorId!};
  late final _chowk = [
    for (final e in widget.current)
      if (e.chowkTrade != null) (TextEditingController(text: e.chowkTrade), TextEditingController(text: '${e.chowkCount ?? 1}')),
  ];

  @override
  void dispose() {
    for (final c in _chowk) {
      c.$1.dispose();
      c.$2.dispose();
    }
    super.dispose();
  }

  List<Map<String, Object?>> get _entries => [
        for (final w in _workers) {'worker_id': w},
        for (final c in _contractors) {'contractor_id': c},
        for (final c in _chowk)
          if (c.$1.text.trim().isNotEmpty && (int.tryParse(c.$2.text.trim()) ?? 0) > 0)
            {'chowk_trade': c.$1.text.trim(), 'chowk_count': int.parse(c.$2.text.trim())},
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final people = ref.watch(peopleProvider(widget.firmId)).value ?? const <Person>[];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.planEdit, style: Theme.of(context).textTheme.titleLarge),
        Flexible(
          child: ListView(shrinkWrap: true, children: [
            for (final p in people.where((p) => p.active))
              CheckboxListTile(
                key: Key('plan.person.${p.id}'),
                value: p is Worker ? _workers.contains(p.id) : _contractors.contains(p.id),
                title: Text(p.name),
                subtitle: Text(p is Contractor ? l10n.planContractor : (p.trade ?? '')),
                onChanged: (v) => setState(() {
                  final set = p is Worker ? _workers : _contractors;
                  v == true ? set.add(p.id) : set.remove(p.id);
                }),
              ),
            for (final c in _chowk)
              Row(children: [
                Expanded(child: TextField(controller: c.$1, decoration: InputDecoration(labelText: l10n.planChowkTrade))),
                const SizedBox(width: 8),
                SizedBox(
                  width: 80,
                  child: TextField(controller: c.$2, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: l10n.planChowkCount)),
                ),
              ]),
            TextButton.icon(
              onPressed: () => setState(() => _chowk.add((TextEditingController(), TextEditingController(text: '1')))),
              icon: const Icon(Icons.add),
              label: Text(l10n.planAddChowk),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('plan.save'),
          onPressed: () async {
            final navigator = Navigator.of(context);
            final n = await runMaterialsAction(context,
                () => ref.read(labourRepositoryProvider).setDayPlan(widget.firmId, widget.date, widget.projectId, _entries));
            if (n != null) navigator.pop(true);
          },
          child: Text(l10n.actionSave),
        ),
      ]),
    );
  }
}
