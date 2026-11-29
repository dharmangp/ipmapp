import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../team/state/team_providers.dart';
import 'payments_tab.dart';
import 'people_tab.dart';
import 'plan_tab.dart';
import 'salary_tab.dart';
import 'today_tab.dart';

enum LabourTab { today, plan, people, payments, salary }

/// Labour for office and site roles. `?tab=<name>` picks the tab.
class LabourHubPage extends ConsumerWidget {
  const LabourHubPage({super.key, this.tab = LabourTab.today});

  final LabourTab tab;

  static LabourTab tabFrom(String? name) => LabourTab.values.firstWhere((t) => t.name == name, orElse: () => LabourTab.today);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    bool can(String key) => ref.watch(myPermissionProvider(key)).value ?? false;
    final canPay = can('payroll.manage') || can('money.view');
    final tabs = [
      LabourTab.today,
      LabourTab.plan,
      LabourTab.people,
      if (canPay || can('approvals.approve') || can('labour.manage') || can('attendance.mark')) LabourTab.payments,
      if (canPay) LabourTab.salary,
    ];
    final index = tabs.indexOf(tab).clamp(0, tabs.length - 1);
    String label(LabourTab t) => switch (t) {
          LabourTab.today => l10n.labourTabToday,
          LabourTab.plan => l10n.labourTabPlan,
          LabourTab.people => l10n.labourTabPeople,
          LabourTab.payments => l10n.labourTabPayments,
          LabourTab.salary => l10n.labourTabSalary,
        };
    Widget body(LabourTab t) => switch (t) {
          LabourTab.today => const TodayTab(),
          LabourTab.plan => const PlanTab(),
          LabourTab.people => const PeopleTab(),
          LabourTab.payments => const PaymentsTab(),
          LabourTab.salary => const SalaryTab(),
        };
    return DefaultTabController(
      key: ValueKey('labour.${tabs.length}.${tabs[index].name}'),
      length: tabs.length,
      initialIndex: index,
      child: Column(children: [
        TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          onTap: (i) => context.go('/labour?tab=${tabs[i].name}'),
          tabs: [for (final t in tabs) Tab(text: label(t))],
        ),
        Expanded(child: TabBarView(physics: const NeverScrollableScrollPhysics(), children: [for (final t in tabs) body(t)])),
      ]),
    );
  }
}
