import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/models/request.dart' show requestNumber;
import '../../projects/ui/project_labels.dart' show HealthDot;
import '../../reports/models/report.dart';
import '../../reports/state/reports_providers.dart';

String _tm(int n) => 'TM-${n.toString().padLeft(4, '0')}';

/// Home's role sections from `dashboard(firm)`, in order: owner, PM, site, accounts. Each row opens where it belongs.
class DashboardSections extends ConsumerWidget {
  const DashboardSections({super.key, required this.firmId});

  final String firmId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dashboardProvider(firmId)).value;
    if (d == null || d.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (d.owner case final o?) _OwnerSection(o),
      if (d.pm case final p?) _PmSection(p),
      if (d.site case final s?) _SiteSection(s),
      if (d.accounts case final a?) _AccountsSection(a),
    ]);
  }
}

class _Section extends StatelessWidget {
  const _Section({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Text(title, style: Theme.of(context).textTheme.titleMedium),
              ),
              ...children,
            ]),
          ),
        ),
      );
}

Widget _sub(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Text(text, style: Theme.of(context).textTheme.labelLarge),
    );

Widget _row(BuildContext context, String title, String route, {String? subtitle, Widget? leading, Key? key}) => ListTile(
      key: key,
      dense: true,
      leading: leading,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.go(route),
    );

List<Widget> _projects(BuildContext context, AppLocalizations l10n, List<DashProject> ps) => [
      for (final p in ps)
        _row(context, p.name, '/projects/${p.id}?tab=plan',
            key: Key('dash.project.${p.id}'),
            leading: HealthDot(p.health),
            subtitle: [
              '${p.pct}%',
              if (p.spentPaise != null)
                p.budgetPaise == null
                    ? l10n.dashSpent(formatInr(p.spentPaise!))
                    : l10n.dashSpentOf(formatInr(p.spentPaise!), formatInr(p.budgetPaise!)),
            ].join(' · ')),
    ];

List<Widget> _approvals(BuildContext context, AppLocalizations l10n, DashApprovals a) => [
      if (a.materialRequests > 0) _row(context, l10n.dashApproveMaterials(a.materialRequests), '/materials?tab=approvals'),
      if (a.transportRequests > 0) _row(context, l10n.dashApproveTransport(a.transportRequests), '/transport?filter=to_approve'),
      if (a.expenses > 0) _row(context, l10n.dashApproveExpenses(a.expenses), '/money?tab=expenses'),
      if (a.contractorRequests > 0) _row(context, l10n.dashApproveContractors(a.contractorRequests), '/labour?tab=payments'),
    ];

class _OwnerSection extends StatelessWidget {
  const _OwnerSection(this.o);

  final OwnerDash o;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final approvals = _approvals(context, l10n, o.approvals);
    return _Section(key: const Key('dash.owner'), title: l10n.dashOwnerTitle, children: [
      ..._projects(context, l10n, o.projects),
      if (o.vendorDue7dPaise != null && o.vendorDue7dPaise! > 0)
        _row(context, l10n.dashVendorDue7d(formatInr(o.vendorDue7dPaise!)), '/money?tab=purchases'),
      if (o.clientBalanceDuePaise != null && o.clientBalanceDuePaise! > 0)
        _row(context, l10n.dashClientDue(formatInr(o.clientBalanceDuePaise!)), '/money?tab=invoices'),
      if (o.toConfirm != null && o.toConfirm! > 0) _row(context, l10n.dashToConfirm(o.toConfirm!), '/money?tab=purchases'),
      if (o.expensesMonthPaise != null)
        _row(context, l10n.dashExpensesMonth(formatInr(o.expensesMonthPaise!)), '/money?tab=expenses'),
      if (o.stockLow > 0) _row(context, l10n.dashStockLow(o.stockLow), '/materials?tab=stock'),
      if (approvals.isNotEmpty) ...[_sub(context, l10n.dashApprovals), ...approvals],
      if (o.waiting.isNotEmpty) ...[
        _sub(context, l10n.dashWaiting2d),
        for (final w in o.waiting)
          _row(
            context,
            '${w.kind == 'transport' ? _tm(w.number) : requestNumber(w.number)} · ${l10n.dashDays(w.days)}',
            w.kind == 'transport' ? '/transport/${w.id}' : '/materials/requests/${w.id}',
            subtitle: w.title,
          ),
      ],
    ]);
  }
}

class _PmSection extends StatelessWidget {
  const _PmSection(this.p);

  final PmDash p;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final approvals = _approvals(context, l10n, p.approvals);
    return _Section(key: const Key('dash.pm'), title: l10n.dashPmTitle, children: [
      ..._projects(context, l10n, p.projects),
      if (p.projects.isEmpty) ListTile(dense: true, title: Text(l10n.dashNoProjects)),
      if (p.slipping.isNotEmpty) ...[
        _sub(context, l10n.dashSlipping),
        for (final s in p.slipping)
          _row(context, [if (s.code != null) s.code!, s.name].join(' '), '/projects/${s.projectId}?tab=plan',
              subtitle: '${s.project} · ${l10n.dashDaysLate(s.daysLate)}'),
      ],
      if (approvals.isNotEmpty) ...[_sub(context, l10n.dashApprovals), ...approvals],
    ]);
  }
}

class _SiteSection extends StatelessWidget {
  const _SiteSection(this.s);

  final SiteDash s;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _Section(key: const Key('dash.site'), title: l10n.dashSiteTitle, children: [
      _row(context, l10n.dprPlannedPresent(s.planned, s.present), '/labour?tab=today', leading: const Icon(Icons.groups_outlined)),
      _sub(context, l10n.dashTodaysPlan),
      if (s.todayPlan.isEmpty) ListTile(dense: true, title: Text(l10n.dashNothingPlanned)),
      for (final r in s.todayPlan) _row(context, '${r.name} · ${r.project}', '/labour?tab=plan'),
      if (s.openIssues.isNotEmpty) ...[
        _sub(context, l10n.dashOpenIssues),
        for (final i in s.openIssues)
          _row(context, i.title, '/projects/${i.projectId}?tab=issues',
              subtitle: '${i.project} · ${l10n.dashOpenDays(i.daysOpen)}'),
      ],
    ]);
  }
}

class _AccountsSection extends StatelessWidget {
  const _AccountsSection(this.a);

  final AccountsDash a;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _Section(key: const Key('dash.accounts'), title: l10n.dashAccountsTitle, children: [
      if (a.vendorOutstandingPaise != null)
        _row(context, l10n.dashVendorOutstanding(formatInr(a.vendorOutstandingPaise!)), '/money?tab=purchases',
            subtitle: (a.vendorOverduePaise ?? 0) > 0 ? l10n.dashVendorOverdue(formatInr(a.vendorOverduePaise!)) : null),
      if (a.clientBalanceDuePaise != null)
        _row(context, l10n.dashClientDue(formatInr(a.clientBalanceDuePaise!)), '/money?tab=invoices'),
      if (a.unverifiedVendor > 0) _row(context, l10n.dashUnverifiedVendor(a.unverifiedVendor), '/money?tab=purchases'),
      if (a.unverifiedLabour > 0) _row(context, l10n.dashUnverifiedLabour(a.unverifiedLabour), '/labour?tab=payments'),
      if (a.gstMissing > 0) _row(context, l10n.dashGstMissing(a.gstMissing), '/money?tab=purchases'),
      if (a.billPendingRequests > 0) _row(context, l10n.dashBillPending(a.billPendingRequests), '/materials?tab=requests'),
      if (a.unverifiedVendor + a.unverifiedLabour + a.gstMissing + a.billPendingRequests == 0 && a.vendorOutstandingPaise == null)
        ListTile(dense: true, title: Text(l10n.dashAllClear)),
    ]);
  }
}
