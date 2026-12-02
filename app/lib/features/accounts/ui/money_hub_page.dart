import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../team/state/team_providers.dart';
import 'expenses_tab.dart';
import 'invoices_tab.dart';
import 'purchases_tab.dart';
import 'vendors_tab.dart';

enum MoneyTab { expenses, purchases, vendors, invoices }

/// Money for office and site roles. `?tab=<name>` picks the tab; tabs follow permissions.
class MoneyHubPage extends ConsumerWidget {
  const MoneyHubPage({super.key, this.tab = MoneyTab.expenses});

  final MoneyTab tab;

  static MoneyTab tabFrom(String? name) => MoneyTab.values.firstWhere((t) => t.name == name, orElse: () => MoneyTab.expenses);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    bool can(String key) => ref.watch(myPermissionProvider(key)).value ?? false;
    final accounts = can('accounts.manage') || can('money.view');
    final tabs = [
      if (can('expenses.submit') || can('expenses.view') || can('approvals.approve') || accounts) MoneyTab.expenses,
      if (accounts || can('materials.buy')) MoneyTab.purchases,
      if (accounts) MoneyTab.vendors,
      if (accounts) MoneyTab.invoices,
    ];
    if (tabs.isEmpty) return const SizedBox.shrink();
    final index = tabs.indexOf(tab).clamp(0, tabs.length - 1);
    String label(MoneyTab t) => switch (t) {
          MoneyTab.expenses => l10n.moneyTabExpenses,
          MoneyTab.purchases => l10n.moneyTabPurchases,
          MoneyTab.vendors => l10n.moneyTabVendors,
          MoneyTab.invoices => l10n.moneyTabInvoices,
        };
    Widget body(MoneyTab t) => switch (t) {
          MoneyTab.expenses => const ExpensesTab(),
          MoneyTab.purchases => const PurchasesTab(),
          MoneyTab.vendors => const VendorsTab(),
          MoneyTab.invoices => const InvoicesTab(),
        };
    return DefaultTabController(
      key: ValueKey('money.${tabs.length}.${tabs[index].name}'),
      length: tabs.length,
      initialIndex: index,
      child: Column(children: [
        Row(children: [
          Expanded(
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (i) => context.go('/money?tab=${tabs[i].name}'),
              tabs: [for (final t in tabs) Tab(text: label(t))],
            ),
          ),
          if (can('accounts.manage'))
            IconButton(
              key: const Key('money.tally'),
              tooltip: l10n.tallyTitle,
              onPressed: () => context.go('/money/tally'),
              icon: const Icon(Icons.output),
            ),
        ]),
        Expanded(child: TabBarView(physics: const NeverScrollableScrollPhysics(), children: [for (final t in tabs) body(t)])),
      ]),
    );
  }
}
