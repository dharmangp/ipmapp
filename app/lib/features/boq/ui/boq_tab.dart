import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/models/project.dart';
import '../../team/state/team_providers.dart';
import '../data/boq_repository.dart';
import '../models/boq.dart';
import '../state/boq_providers.dart';
import 'boq_sheets.dart';

/// The project's BOQ: contract vs measured vs billed per line and in total, with measure, change order, history,
/// import and running bills.
class BoqTab extends ConsumerWidget {
  const BoqTab({super.key, required this.project});

  final ProjectDetail project;

  Future<void> _act(BuildContext context, WidgetRef ref, Future<void> Function() action) =>
      runMaterialsAction(context, action, after: () => refreshBoq(ref));

  Future<void> _measure(BuildContext context, WidgetRef ref, BoqLine l) async {
    final r = await showModalBottomSheet<(DateTime, double, String?)>(
        context: context, isScrollControlled: true, builder: (_) => MeasureSheet(line: l));
    if (r == null || !context.mounted) return;
    await _act(context, ref, () async {
      await ref.read(boqRepositoryProvider).recordMbEntry(l.id, r.$1, r.$2, r.$3);
    });
  }

  Future<void> _change(BuildContext context, WidgetRef ref, BoqLine l) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final p = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => ChangeOrderDialog(line: l));
    if (p == null || !context.mounted) return;
    final id = await runMaterialsAction(context, () => ref.read(boqRepositoryProvider).recordChangeOrder(l.id, p),
        after: () => refreshBoq(ref));
    if (id != null) messenger.showSnackBar(SnackBar(content: Text(l10n.boqChangeDone)));
  }

  Future<void> _history(BuildContext context, WidgetRef ref, BoqLine l) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => MbHistorySheet(
          line: l,
          onDelete: (e) => _act(ctx, ref, () => ref.read(boqRepositoryProvider).deleteMbEntry(e.id)),
        ),
      );

  Future<void> _bill(BuildContext context, WidgetRef ref, List<BoqLine> billable) async {
    final router = GoRouter.of(context);
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final canOpen = (ref.read(myPermissionProvider('accounts.manage')).value ?? false) ||
        (ref.read(myPermissionProvider('money.view')).value ?? false);
    final p = await showModalBottomSheet<Map<String, dynamic>>(
        context: context, isScrollControlled: true, builder: (_) => RunningBillSheet(lines: billable));
    if (p == null || !context.mounted) return;
    final id = await runMaterialsAction(context, () => ref.read(boqRepositoryProvider).createRunningBill(project.id, p),
        after: () => refreshBoq(ref));
    if (id == null) return;
    if (canOpen) {
      router.go('/money/invoice/$id');
    } else {
      messenger.showSnackBar(SnackBar(content: Text(l10n.boqBillSentToAccounts)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final manage = ref.watch(myPermissionProvider('boq.manage')).value ?? false;
    final measure = ref.watch(myPermissionProvider('boq.measure')).value ?? false;
    final canBill = manage || (ref.watch(myPermissionProvider('accounts.manage')).value ?? false);
    return asyncBody(
      context,
      ref.watch(boqSummaryProvider(project.id)),
      (s) {
        final billable = [for (final l in s.lines) if (l.billableQty > 0) l];
        final groups = <String, List<BoqLine>>{};
        for (final l in s.lines) {
          groups.putIfAbsent(l.category ?? l10n.boqUncategorised, () => []).add(l);
        }
        return RefreshIndicator(
          onRefresh: () async => refreshBoq(ref),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (manage)
                FilledButton.tonalIcon(
                  key: const Key('boq.import'),
                  onPressed: () => context.go('/projects/${project.id}/boq/import'),
                  icon: const Icon(Icons.upload_file),
                  label: Text(l10n.boqImport),
                ),
              if (canBill && billable.isNotEmpty)
                FilledButton.icon(
                  key: const Key('boq.runningBill'),
                  onPressed: () => _bill(context, ref, billable),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(l10n.boqRunningBill),
                ),
            ]),
            if (s.hasMoney)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(spacing: 24, runSpacing: 8, children: [
                    Text(l10n.boqContractTotal(formatInr(s.contractPaise!)), style: theme.textTheme.titleSmall),
                    Text(l10n.boqDoneTotal(formatInr(s.donePaise!)), style: theme.textTheme.titleSmall),
                    Text(l10n.boqBilledTotal(formatInr(s.billedPaise!)), style: theme.textTheme.titleSmall),
                  ]),
                ),
              ),
            if (s.lines.isEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text(l10n.boqNone)),
            for (final g in groups.entries) ...[
              Padding(padding: const EdgeInsets.only(top: 16, bottom: 4), child: Text(g.key, style: theme.textTheme.titleMedium)),
              for (final l in g.value)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${l.label} · ${boqQty(l.measuredQty)} / ${boqQty(l.contractQty)} ${l.unit}', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: l.pct / 100),
                      const SizedBox(height: 4),
                      Text([
                        if (l.room != null) l.room!,
                        if (l.changeQty != 0) l10n.boqChanges('${l.changeQty > 0 ? '+' : ''}${boqQty(l.changeQty)} ${l.unit}'),
                        l10n.boqBilledQty(boqQty(l.billedQty), l.unit),
                      ].join(' · ')),
                      if (l.contractPaise != null)
                        Text(l10n.boqLineMoney(formatInr(l.ratePaise!), formatInr(l.contractPaise!), formatInr(l.donePaise!))),
                      Wrap(spacing: 4, children: [
                        if (measure)
                          TextButton.icon(
                            key: Key('boq.measure.${l.id}'),
                            onPressed: () => _measure(context, ref, l),
                            icon: const Icon(Icons.straighten),
                            label: Text(l10n.boqMeasure),
                          ),
                        if (manage)
                          TextButton.icon(
                            key: Key('boq.change.${l.id}'),
                            onPressed: () => _change(context, ref, l),
                            icon: const Icon(Icons.edit_note),
                            label: Text(l10n.boqChangeOrder),
                          ),
                        TextButton.icon(
                          key: Key('boq.history.${l.id}'),
                          onPressed: () => _history(context, ref, l),
                          icon: const Icon(Icons.history),
                          label: Text(l10n.boqHistory),
                        ),
                      ]),
                    ]),
                  ),
                ),
            ],
          ]),
        );
      },
      onRetry: () => ref.invalidate(boqSummaryProvider(project.id)),
    );
  }
}
