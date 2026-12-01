import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/layout/app_shell.dart';
import 'package:ipmapp/features/approvals/data/approvals_repository.dart';
import 'package:ipmapp/features/approvals/models/approval.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/home/ui/home_page.dart';
import 'package:ipmapp/features/portal/data/portal_repository.dart';
import 'package:ipmapp/features/portal/models/portal.dart';
import 'package:ipmapp/features/portal/ui/portal_approval_page.dart';
import 'package:ipmapp/features/portal/ui/portal_project_page.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_approvals_repository.dart';
import '../../helpers/fake_portal_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Map<String, dynamic> _project({int openSnags = 1}) => {
      'project': {'id': 'p1', 'name': 'Sharma Residence', 'status': 'active', 'start_date': '2026-11-01', 'pct': 40, 'firm_name': 'Mehta Interiors'},
      'phases': [
        {'name': 'Design', 'pct': 100, 'activities': [
          {'code': '1', 'name': 'Site survey', 'status': 'done', 'planned_start': '2026-11-01', 'planned_end': '2026-11-02'},
        ]},
      ],
      'upcoming': [{'code': '16', 'name': 'Laminate finishing', 'status': 'not_started', 'planned_start': '2026-12-10'}],
      'photos': [],
      'reports': [],
      'money': {
        'invoices': [
          {'id': 'i1', 'number': 'INV/2026-27/0001', 'kind': 'tax_invoice', 'issue_date': '2026-12-01', 'total_paise': 11800000,
            'balance_paise': 5620000, 'public_token': 'tok123'},
        ],
        'receipts': [{'received_on': '2026-12-01', 'amount_paise': 5000000, 'mode': 'bank'}],
        'balance_due_paise': 5620000,
      },
      'variations': [
        {'id': 'v1', 'title': 'Extra shelf', 'amount_paise': 500000, 'status': 'draft'},
      ],
      'snags': [{'title': 'Door scratch', 'room': 'Bedroom', 'status': openSnags > 0 ? 'open' : 'closed'}],
      'signoffs': {'snag_list': null, 'handover': null},
      'open_snags': openSnags,
      'approvals': [{'id': 'a1', 'title': 'Kitchen laminate', 'category': 'laminate', 'status': 'pending', 'revision': 1}],
      'comments': [],
    };

Future<(FakePortalRepository, FakeProjectsRepository)> _pumpProject(WidgetTester tester, String tab) async {
  final repo = FakePortalRepository();
  repo.results['portalProject'] = () => Future.value(PortalProject.fromJson(_project()));
  repo.results['clientSignoff'] = () => Future.value('s1');
  final projects = FakeProjectsRepository();
  await pumpRouted(tester,
      initial: '/portal/p1?tab=$tab',
      size: const Size(900, 1600),
      routes: [
        GoRoute(
            path: '/portal/:project',
            builder: (_, s) => PortalProjectPage(projectId: s.pathParameters['project']!, tab: s.uri.queryParameters['tab'])),
        stubRoute('/i/:token'),
        stubRoute('/portal/approvals/:id'),
      ],
      overrides: [
        ...signedInOverrides(roles: const [AppRole.client], permissions: const {}),
        portalRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(projects),
      ]);
  return (repo, projects);
}

void main() {
  testWidgets('a client-only session gets the portal home and no firm navigation', (tester) async {
    final repo = FakePortalRepository()
      ..results['portalProjects'] = () => Future.value([
            PortalProjectCard.fromJson({'id': 'p1', 'firm_id': 'f1', 'firm_name': 'Mehta Interiors', 'name': 'Sharma Residence',
              'status': 'active', 'pct': 40, 'pending_approvals': 1}),
          ]);
    await pumpRouted(tester,
        initial: '/',
        routes: [
          ShellRoute(
            builder: (_, s, child) => AppShell(location: s.uri.path, child: child),
            routes: [GoRoute(path: '/', builder: (_, _) => const HomePage()), stubRoute('/portal/:project')],
          ),
        ],
        overrides: [
          ...signedInOverrides(roles: const [AppRole.client], permissions: const {}),
          portalRepositoryProvider.overrideWithValue(repo),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        ]);
    expect(find.text('Sharma Residence · 40 %'), findsOneWidget);
    expect(find.text('Projects'), findsNothing);
    expect(find.text('Materials'), findsNothing);
    expect(find.text('Money'), findsNothing);
  });

  testWidgets('changes: reject needs a reason; approve decides', (tester) async {
    final (repo, _) = await _pumpProject(tester, 'changes');
    await tester.tap(find.byKey(const Key('variation.reject.v1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('reason.confirm'))).onPressed, isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('variation.approve.v1')));
    await tester.pumpAndSettle();
    expect(repo.last('clientDecideVariation'), ['v1', true, null]);
  });

  testWidgets('handover: open snags block the handover sign-off; the snag list can be accepted', (tester) async {
    final (repo, _) = await _pumpProject(tester, 'handover');
    expect(tester.widget<FilledButton>(find.byKey(const Key('signoff.handover.accept'))).onPressed, isNull);
    expect(find.text('Snags still open'), findsOneWidget);
    await tester.tap(find.byKey(const Key('signoff.snag_list.accept')));
    await tester.pumpAndSettle();
    expect(repo.last('clientSignoff'), ['p1', SignoffKind.snagList, true, null]);
  });

  testWidgets('money shows the balance and opens an invoice', (tester) async {
    await _pumpProject(tester, 'money');
    expect(find.text('Balance due ₹56,200'), findsOneWidget);
    await tester.tap(find.byKey(const Key('portal.invoice.i1')));
    await tester.pumpAndSettle();
    expect(find.text('route:/i/tok123'), findsOneWidget);
  });

  testWidgets('comments post through the projects repository', (tester) async {
    final (_, projects) = await _pumpProject(tester, 'comments');
    await tester.enterText(find.byKey(const Key('comment.input')), 'Looks great');
    await tester.tap(find.byKey(const Key('comment.send')));
    await tester.pumpAndSettle();
    expect(projects.calls['addComment']!.last, ['p1', 'Looks great', false]);
  });

  testWidgets('approving needs an option; changes need a comment', (tester) async {
    final repo = FakeApprovalsRepository()
      ..results['getApprovalItem'] = () => Future.value(ApprovalItem.fromJson({
            'id': 'a1', 'project_id': 'p1', 'title': 'Kitchen laminate', 'category': 'laminate', 'status': 'pending', 'revision': 1,
            'created_at': '2026-12-01T05:00:00Z',
            'options': [
              {'id': 'o1', 'revision': 1, 'label': 'Oak', 'position': 1, 'files': []},
              {'id': 'o2', 'revision': 1, 'label': 'Walnut', 'position': 2, 'files': []},
            ],
            'responses': [],
          }));
    await pumpRouted(tester,
        initial: '/portal/approvals/a1',
        size: const Size(900, 1600),
        routes: [GoRoute(path: '/portal/approvals/:id', builder: (_, s) => PortalApprovalPage(itemId: s.pathParameters['id']!))],
        overrides: [
          ...signedInOverrides(roles: const [AppRole.client], permissions: const {}),
          approvalsRepositoryProvider.overrideWithValue(repo),
        ]);
    expect(tester.widget<FilledButton>(find.byKey(const Key('respond.approve'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('respond.changes')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('reason.confirm'))).onPressed, isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('portal.option.o2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('respond.approve')));
    await tester.pumpAndSettle();
    expect(repo.last('respondApproval'), ['a1', 'o2', ApprovalResponseKind.approved, null]);
  });
}
