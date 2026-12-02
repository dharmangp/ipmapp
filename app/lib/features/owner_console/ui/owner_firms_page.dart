import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/firm_status_summary.dart';
import '../data/owner_console_repository.dart';
import '../state/owner_providers.dart';
import 'firm_status_labels.dart';

/// Every firm on the platform, searchable and filterable by status. Row keys: `owner.firm.<id>`.
class OwnerFirmsPage extends ConsumerStatefulWidget {
  const OwnerFirmsPage({super.key});

  @override
  ConsumerState<OwnerFirmsPage> createState() => _OwnerFirmsPageState();
}

class _OwnerFirmsPageState extends ConsumerState<OwnerFirmsPage> {
  String _query = '';
  FirmStatus? _status;

  List<OwnerFirm> _filter(List<OwnerFirm> all) {
    final q = _query.trim().toLowerCase();
    return [
      for (final f in all)
        if ((_status == null || f.status == _status) &&
            (q.isEmpty || f.name.toLowerCase().contains(q) || (f.ownerEmail ?? '').toLowerCase().contains(q)))
          f,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firms = ref.watch(ownerFirmsProvider);
    final date = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    final wide = MediaQuery.sizeOf(context).width >= 1024;

    Widget body;
    if (firms.hasError) {
      body = Text(appErrorMessage(l10n, appErrorFrom(firms.error!)));
    } else if (!firms.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final rows = _filter(firms.value!);
      if (wide) {
        body = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            columns: [
              DataColumn(label: Text(l10n.ownerColFirm)),
              DataColumn(label: Text(l10n.ownerColStatus)),
              DataColumn(label: Text(l10n.ownerColPlan)),
              DataColumn(label: Text(l10n.ownerColCoreUsers), numeric: true),
              DataColumn(label: Text(l10n.ownerColProjects), numeric: true),
              DataColumn(label: Text(l10n.ownerColMembers), numeric: true),
              DataColumn(label: Text(l10n.ownerColStorage), numeric: true),
              DataColumn(label: Text(l10n.ownerColAi), numeric: true),
              DataColumn(label: Text(l10n.ownerColOwner)),
              DataColumn(label: Text(l10n.ownerColCreated)),
              DataColumn(label: Text(l10n.ownerColTrialEnds)),
            ],
            rows: [
              for (final f in rows)
                DataRow(
                  key: ValueKey('owner.firm.${f.id}'),
                  onSelectChanged: (_) => context.go('/owner/firms/${f.id}'),
                  cells: [
                    DataCell(Text(f.name, key: Key('owner.firm.${f.id}'))),
                    DataCell(FirmStatusChip(f.status)),
                    DataCell(Text(f.planId)),
                    DataCell(Text('${f.coreUsers}')),
                    DataCell(Text('${f.activeProjects}', key: Key('owner.projects.${f.id}'))),
                    DataCell(Text('${f.membersTotal}')),
                    DataCell(Text(formatMegabytes(f.storageBytes))),
                    DataCell(Text('${f.aiUsedMonth}', key: Key('owner.ai.${f.id}'))),
                    DataCell(Text(f.ownerEmail ?? '—')),
                    DataCell(Text(date.format(f.createdAt))),
                    DataCell(Text(f.status == FirmStatus.trial ? date.format(f.trialEndsAt) : '—')),
                  ],
                ),
            ],
          ),
        );
      } else {
        body = Column(
          children: [
            for (final f in rows)
              Card(
                key: Key('owner.firm.${f.id}'),
                child: ListTile(
                  title: Text(f.name),
                  subtitle: Text([
                    f.planId,
                    l10n.ownerCoreUsersShort(f.coreUsers),
                    l10n.ownerProjectsShort(f.activeProjects),
                    '${formatMegabytes(f.storageBytes)} MB',
                    l10n.ownerAiShort(f.aiUsedMonth),
                    if (f.ownerEmail != null) f.ownerEmail!,
                  ].join(' · ')),
                  trailing: FirmStatusChip(f.status),
                  onTap: () => context.go('/owner/firms/${f.id}'),
                ),
              ),
          ],
        );
      }
    }

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(ownerFirmsProvider),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(child: Text(l10n.navOwnerConsole, style: Theme.of(context).textTheme.headlineSmall)),
              TextButton.icon(
                key: const Key('owner.aiLimits'),
                onPressed: () => showDialog<void>(context: context, builder: (_) => const _AiLimitsDialog()),
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(l10n.ownerAiLimits),
              ),
              TextButton.icon(
                key: const Key('owner.settings'),
                onPressed: () => context.go('/owner/settings'),
                icon: const Icon(Icons.receipt_long_outlined),
                label: Text(l10n.platformSettingsTitle),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('owner.search'),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: l10n.ownerSearch),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                key: const Key('owner.filter.all'),
                label: Text(l10n.ownerFilterAll),
                selected: _status == null,
                onSelected: (_) => setState(() => _status = null),
              ),
              for (final s in FirmStatus.values)
                ChoiceChip(
                  key: Key('owner.filter.${s.db}'),
                  label: Text(firmStatusLabel(l10n, s)),
                  selected: _status == s,
                  onSelected: (_) => setState(() => _status = s),
                ),
            ],
          ),
          const SizedBox(height: 12),
          body,
        ],
      ),
    );
  }
}

/// The monthly AI request limit per plan. Keys: `owner.aiLimit.<planId>`, `owner.aiLimit.save`.
class _AiLimitsDialog extends ConsumerStatefulWidget {
  const _AiLimitsDialog();

  @override
  ConsumerState<_AiLimitsDialog> createState() => _AiLimitsDialogState();
}

class _AiLimitsDialogState extends ConsumerState<_AiLimitsDialog> {
  List<PlanOption>? _plans;
  final _limits = <String, TextEditingController>{};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(ownerConsoleRepositoryProvider).listPlans().then((plans) {
      if (!mounted) return;
      setState(() {
        _plans = plans;
        for (final p in plans) {
          _limits[p.id] = TextEditingController(text: '${p.aiMonthlyLimit}');
        }
      });
    });
  }

  @override
  void dispose() {
    for (final c in _limits.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? _value(String id) {
    final n = int.tryParse(_limits[id]!.text.trim());
    return n != null && n >= 0 && n <= 100000 ? n : null;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final repo = ref.read(ownerConsoleRepositoryProvider);
      for (final p in _plans!) {
        final v = _value(p.id)!;
        if (v != p.aiMonthlyLimit) await repo.setPlanAiLimit(p.id, v);
      }
      nav.pop();
    } catch (e) {
      if (mounted) setState(() => _error = appErrorMessage(l10n, appErrorFrom(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final plans = _plans;
    final valid = plans != null && plans.every((p) => _value(p.id) != null);
    return AlertDialog(
      title: Text(l10n.ownerAiLimits),
      content: plans == null
          ? const SizedBox(height: 48, child: Center(child: CircularProgressIndicator()))
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l10n.ownerAiLimitsHelp),
              for (final p in plans)
                TextField(
                  key: Key('owner.aiLimit.${p.id}'),
                  controller: _limits[p.id],
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: p.name),
                  onChanged: (_) => setState(() {}),
                ),
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ]),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(key: const Key('owner.aiLimit.save'), onPressed: valid && !_busy ? _save : null, child: Text(l10n.actionSave)),
      ],
    );
  }
}
