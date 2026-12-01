import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../team/state/team_providers.dart';
import '../data/accounts_repository.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'expense_sheet.dart';
import 'money_labels.dart';

/// Expenses and petty-cash slips: mine, to approve, all.
class ExpensesTab extends ConsumerStatefulWidget {
  const ExpensesTab({super.key});

  @override
  ConsumerState<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends ConsumerState<ExpensesTab> {
  String? _filter;

  Future<void> _add(String firmId) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ExpenseSheet(firmId: firmId),
    );
  }

  Future<void> _decide(Expense e, bool approve) async {
    final l10n = AppLocalizations.of(context);
    String? reason;
    if (!approve) {
      reason = await askReason(context, title: l10n.requestReject, confirm: l10n.requestReject);
      if (reason == null || !mounted) return;
    }
    await runMaterialsAction(context, () => ref.read(accountsRepositoryProvider).decideExpense(e.id, approve, reason),
        after: () => refreshMoney(ref));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    bool can(String key) => ref.watch(myPermissionProvider(key)).value ?? false;
    final canApprove = can('approvals.approve');
    final seesAll = can('expenses.view') || can('accounts.manage') || canApprove;
    final canSubmit = can('expenses.submit');
    final filters = {
      'mine': l10n.expFilterMine,
      if (canApprove) 'to_approve': l10n.expFilterToApprove,
      if (seesAll) 'all': l10n.expFilterAll,
    };
    final filter = _filter ?? (canApprove ? 'to_approve' : (seesAll ? 'all' : 'mine'));
    final userId = ref.watch(currentUserIdProvider);
    final petty = userId == null ? null : ref.watch(pettyBalanceProvider((firmId, userId))).value;

    return Scaffold(
      floatingActionButton: canSubmit
          ? FloatingActionButton.extended(
              key: const Key('expenses.add'),
              onPressed: () => _add(firmId),
              icon: const Icon(Icons.add),
              label: Text(l10n.expAdd),
            )
          : null,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        if (petty != null && petty != 0)
          Card(
            key: const Key('expenses.petty'),
            child: ListTile(leading: const Icon(Icons.account_balance_wallet_outlined), title: Text(l10n.expPettyBalance(formatInr(petty)))),
          ),
        Wrap(spacing: 8, children: [
          for (final f in filters.entries)
            ChoiceChip(
              key: Key('exp.filter.${f.key}'),
              label: Text(f.value),
              selected: filter == f.key,
              onSelected: (_) => setState(() => _filter = f.key),
            ),
        ]),
        const SizedBox(height: 8),
        asyncBody(context, ref.watch(expensesProvider((firmId, filter))), (rows) {
          if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.expEmpty));
          return Column(children: [
            for (final e in rows)
              Card(
                child: ListTile(
                  title: Text('${e.description} · ${formatInr(e.amountPaise)}'),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text([
                      e.projectName,
                      e.costHeadName,
                      shortDate(context, e.spentOn),
                      if (e.submittedByName != null && !e.mine) e.submittedByName!,
                      expenseStatusLabel(l10n, e.status),
                      if (e.rejectReason != null) e.rejectReason!,
                    ].join(' · ')),
                    if (e.overBudget || e.overCap)
                      Wrap(children: [
                        if (e.overBudget) flagChip(context, l10n.expOverBudget),
                        if (e.overCap) flagChip(context, l10n.expOverCap),
                      ]),
                  ]),
                  leading: Icon(e.pettyCash ? Icons.account_balance_wallet_outlined : Icons.receipt_long_outlined),
                  trailing: e.status == ExpenseStatus.submitted && canApprove && !e.mine
                      ? Wrap(spacing: 4, children: [
                          TextButton(key: Key('expense.approve.${e.id}'), onPressed: () => _decide(e, true), child: Text(l10n.requestApprove)),
                          TextButton(key: Key('expense.reject.${e.id}'), onPressed: () => _decide(e, false), child: Text(l10n.requestReject)),
                        ])
                      : null,
                ),
              ),
          ]);
        }, onRetry: () => refreshMoney(ref)),
      ]),
    );
  }
}
