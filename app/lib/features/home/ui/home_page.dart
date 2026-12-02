import '../../accounts/state/accounts_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/brand_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/firm_providers.dart';
import '../../firm/state/session_controller.dart';
import '../../firm/ui/firm_status_banner.dart';
import '../../firm/ui/role_labels.dart';
import '../../../core/money/quantity.dart';
import '../../labour/state/labour_providers.dart';
import '../../materials/data/materials_repository.dart';
import '../../materials/state/materials_providers.dart';
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../../projects/ui/project_labels.dart';
import '../../approvals/state/approvals_providers.dart';
import '../../firm/models/app_role.dart';
import '../../portal/ui/portal_home.dart';
import 'dashboard_sections.dart';

/// Stage 1 home: firm status, and shortcuts to Team and the owner console.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    final firm = session.activeFirm;
    if (firm == null) return const SizedBox.shrink();
    // A client sees the portal instead of the firm's Home.
    if (firm.roles.isNotEmpty && firm.roles.every((r) => r == AppRole.client)) return const PortalHome();
    final status = ref.watch(firmStatusSummaryProvider(firm.id));
    final projects = ([...?ref.watch(projectsListProvider(firm.id)).value?.where((p) => p.status.usesSlot)]
          ..sort((a, b) => b.health.index.compareTo(a.health.index)))
        .take(3)
        .toList();
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (status.value case final s?) ...[FirmStatusBanner(summary: s), const SizedBox(height: 16)],
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: BrandColors.brandGradient, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.homeWelcome(firm.name),
                  style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(rolesLabel(l10n, firm.roles), style: const TextStyle(color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Tile(
              key: const Key('home.projects'),
              icon: Icons.architecture_outlined,
              title: l10n.navProjects,
              body: l10n.homeProjectsTileBody,
              onTap: () => context.go('/projects'),
            ),
            _Tile(
              key: const Key('home.ask'),
              icon: Icons.auto_awesome_outlined,
              title: l10n.askTitle,
              body: l10n.homeAskTileBody,
              onTap: () => context.go('/ask'),
            ),
            _Tile(
              key: const Key('home.materials'),
              icon: Icons.inventory_2_outlined,
              title: l10n.navMaterials,
              body: l10n.homeMaterialsTileBody,
              onTap: () => context.go('/materials'),
            ),
            _Tile(
              key: const Key('home.team'),
              icon: Icons.group_outlined,
              title: l10n.navTeam,
              body: l10n.homeTeamTileBody,
              onTap: () => context.go('/team'),
            ),
            if (session.isPlatformAdmin)
              _Tile(
                key: const Key('home.owner'),
                icon: Icons.admin_panel_settings_outlined,
                title: l10n.navOwnerConsole,
                body: l10n.homeOwnerTileBody,
                onTap: () => context.go('/owner'),
              ),
          ],
        ),
        DashboardSections(firmId: firm.id),
        _OverdueApprovalsCard(firmId: firm.id),
        _LabourAlertsCard(firmId: firm.id),
        _MoneyAlertsCard(firmId: firm.id),
        _ApprovalsCard(firmId: firm.id),
        _StockWatchCard(firmId: firm.id),
        // The three projects that most need attention (red first).
        if (projects.isNotEmpty) ...[
          const SizedBox(height: 16),
          for (final p in projects)
            Card(
              child: ListTile(
                key: Key('home.project.${p.id}'),
                leading: HealthDot(p.health),
                title: Text(p.name),
                subtitle: LinearProgressIndicator(value: p.pctComplete / 100),
                trailing: Text('${p.pctComplete}%'),
                onTap: () => context.go('/projects/${p.id}?tab=plan'),
              ),
            ),
        ],
      ],
    );
  }
}

/// Design approvals pending past their due date, for approval authors and approvers. Hidden when none.
class _OverdueApprovalsCard extends ConsumerWidget {
  const _OverdueApprovalsCard({required this.firmId});

  final String firmId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    bool can(String k) => ref.watch(myPermissionProvider(k)).value ?? false;
    if (!(can('design.approvals') || can('approvals.approve'))) return const SizedBox.shrink();
    final rows = ref.watch(overdueApprovalsProvider(firmId)).value ?? const [];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        key: const Key('home.overdueApprovals'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            leading: Icon(Icons.hourglass_bottom, color: Theme.of(context).colorScheme.error),
            title: Text(l10n.homeOverdueApprovals(rows.length), style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final r in rows)
            ListTile(
              dense: true,
              title: Text(l10n.approvalOverdueRow(r.title, r.daysOverdue)),
              subtitle: Text(r.project),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/approvals/${r.id}'),
            ),
        ]),
      ),
    );
  }
}

/// Off-site punches today, missed punch-outs and tomorrow's double bookings, for site and labour roles.
class _LabourAlertsCard extends ConsumerWidget {
  const _LabourAlertsCard({required this.firmId});

  final String firmId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    bool can(String k) => ref.watch(myPermissionProvider(k)).value ?? false;
    if (!(can('attendance.mark') || can('labour.manage') || can('plan.manage'))) return const SizedBox.shrink();
    final a = ref.watch(labourAlertsProvider(firmId)).value;
    if (a == null || a.isEmpty) return const SizedBox.shrink();
    final error = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        key: const Key('home.labourAlerts'),
        child: ListTile(
          leading: Icon(Icons.warning_amber_outlined, color: error),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (a.offSiteToday > 0) Text(l10n.homeOffSite(a.offSiteToday)),
            if (a.missedPunchOuts > 0) Text(l10n.homeMissed(a.missedPunchOuts)),
            if (a.doubleBookingsTomorrow > 0) Text(l10n.homeDoubleBookings(a.doubleBookingsTomorrow)),
          ]),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/labour'),
        ),
      ),
    );
  }
}

/// Money to act on: expenses to approve, heads over budget, bills due or overdue, GST bills missing, payments to
/// confirm, invoices overdue. Only non-zero counts; hidden when nothing is pending.
class _MoneyAlertsCard extends ConsumerWidget {
  const _MoneyAlertsCard({required this.firmId});

  final String firmId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    bool can(String k) => ref.watch(myPermissionProvider(k)).value ?? false;
    if (!(can('money.view') || can('accounts.manage') || can('approvals.approve') || can('budgets.manage') ||
        can('materials.buy'))) {
      return const SizedBox.shrink();
    }
    final a = ref.watch(moneyAlertsProvider(firmId)).value;
    if (a == null || a.isEmpty) return const SizedBox.shrink();
    final lines = <(int, String, String)>[
      (a.expensesToApprove, l10n.homeMoneyExpenses(a.expensesToApprove), '/money?tab=expenses'),
      (a.overBudget, l10n.homeMoneyOverBudget(a.overBudget), '/projects'),
      (a.billsOverdue, l10n.homeMoneyBillsOverdue(a.billsOverdue), '/money?tab=purchases'),
      (a.billsDue7d, l10n.homeMoneyBillsDue(a.billsDue7d), '/money?tab=purchases'),
      (a.missingGstBills, l10n.homeMoneyMissingGst(a.missingGstBills), '/money?tab=purchases'),
      (a.paymentsToConfirm, l10n.homeMoneyToConfirm(a.paymentsToConfirm), '/money?tab=purchases'),
      (a.invoicesOverdue, l10n.homeMoneyInvoicesOverdue(a.invoicesOverdue), '/money?tab=invoices'),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        key: const Key('home.moneyAlerts'),
        child: Column(children: [
          for (final l in lines)
            if (l.$1 > 0)
              ListTile(
                dense: true,
                leading: Icon(Icons.account_balance_wallet_outlined, color: Theme.of(context).colorScheme.error),
                title: Text(l.$2),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(l.$3),
              ),
        ]),
      ),
    );
  }
}

/// "3 requests waiting for approval · oldest 4 days", for approvers. Hidden when nothing waits.
class _ApprovalsCard extends ConsumerWidget {
  const _ApprovalsCard({required this.firmId});

  final String firmId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (!(ref.watch(myPermissionProvider('approvals.approve')).value ?? false)) return const SizedBox.shrink();
    final pending = ref.watch(requestsProvider((firmId, RequestFilter.toApprove))).value ?? const [];
    if (pending.isEmpty) return const SizedBox.shrink();
    final oldest = pending.fold<int>(0, (m, r) => r.waitingDays > m ? r.waitingDays : m);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        key: const Key('home.approvals'),
        child: ListTile(
          leading: const Icon(Icons.fact_check_outlined),
          title: Text([
            l10n.homeApprovalsWaiting(pending.length),
            if (oldest >= 2) l10n.homeApprovalsOldest(oldest),
          ].join(' · ')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/materials?tab=approvals'),
        ),
      ),
    );
  }
}

/// The signed-in person's watched items, low ones first in red. Hidden when nothing is watched.
class _StockWatchCard extends ConsumerWidget {
  const _StockWatchCard({required this.firmId});

  final String firmId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final rows = [...?ref.watch(myStockWatchProvider(firmId)).value]..sort((a, b) => (b.low ? 1 : 0) - (a.low ? 1 : 0));
    if (rows.isEmpty) return const SizedBox.shrink();
    final error = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        key: const Key('home.stockWatch'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l10n.homeStockWatch, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final r in rows.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${r.name} · ${r.locationName} · ${formatQty(r.qty, r.unit)}',
                    style: r.low ? TextStyle(color: error, fontWeight: FontWeight.w600) : null),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => context.go('/materials?tab=stock'), child: Text(l10n.homeOpenStock)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.icon, required this.title, required this.body, required this.onTap});

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, size: 32, color: BrandColors.blue),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.titleMedium),
                      Text(body, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
