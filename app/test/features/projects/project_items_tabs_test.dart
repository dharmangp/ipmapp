import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/clock.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/activity.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:ipmapp/features/projects/models/project_items.dart';
import 'package:ipmapp/features/projects/ui/tabs/issues_tab.dart';
import 'package:ipmapp/features/projects/ui/tabs/snags_tab.dart';
import 'package:ipmapp/features/projects/ui/tabs/variations_tab.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/pump_app.dart';

ProjectDetail withWalkthrough({bool canManage = true}) => fakeDetail(canManage: canManage, phases: [
      Phase(id: 'ph5', name: 'Handover', position: 5, activities: [
        fakeActivity('a27', '27', phaseId: 'ph5', kind: ActivityKind.snagWalkthrough, start: DateTime(2027, 1, 19)),
        fakeActivity('a28', '28', phaseId: 'ph5', kind: ActivityKind.snagRectification, start: DateTime(2027, 1, 20)),
      ]),
    ]);

Snag snag(String id, SnagStatus status) =>
    Snag(id: id, activityId: 'a27', title: 'Snag $id', room: 'Kitchen', status: status, createdAt: DateTime(2027, 1, 19));

Variation variation(String id, int rupees, VariationStatus status) => Variation(
    id: id, title: 'Var $id', amountPaise: rupees * 100, status: status, createdAt: DateTime(2026, 12, 5));

void main() {
  late FakeProjectsRepository repo;

  setUp(() => repo = FakeProjectsRepository());

  Future<void> pumpTab(WidgetTester tester, Widget tab) => pumpRouted(
        tester,
        initial: '/',
        size: const Size(900, 1400),
        routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: tab))],
        overrides: [
          projectsRepositoryProvider.overrideWithValue(repo),
          clockProvider.overrideWithValue(() => DateTime(2027, 1, 22)),
        ],
      );

  testWidgets('snags: banner counts open snags; ticking closes one', (tester) async {
    repo.snags = [snag('s1', SnagStatus.open), snag('s2', SnagStatus.open), snag('s3', SnagStatus.closed)];
    await pumpTab(tester, SnagsTab(project: withWalkthrough()));
    expect(find.text("2 open snags: Snag Rectification can't be finished yet."), findsOneWidget);
    await tester.tap(find.byKey(const Key('snag.check.s1')));
    await tester.pumpAndSettle();
    expect(repo.calls['setSnagStatus']!.single, ['s1', SnagStatus.closed]);
  });

  testWidgets('variations: total counts approved only', (tester) async {
    repo.variations = [
      variation('v1', 100000, VariationStatus.approved),
      variation('v2', 20000, VariationStatus.approved),
      variation('v3', 50000, VariationStatus.rejected),
    ];
    await pumpTab(tester, VariationsTab(project: withWalkthrough()));
    expect(find.text('Approved total ₹1,20,000'), findsOneWidget);
  });

  testWidgets('variations: only managers can add', (tester) async {
    await pumpTab(tester, VariationsTab(project: withWalkthrough(canManage: false)));
    expect(find.byKey(const Key('variation.add')), findsNothing);
  });

  testWidgets('issues: raising one sends the title', (tester) async {
    await pumpTab(tester, IssuesTab(project: withWalkthrough()));
    await tester.tap(find.byKey(const Key('issues.add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('issue.title')), 'Leak near sink');
    await tester.tap(find.byKey(const Key('issue.save')));
    await tester.pumpAndSettle();
    expect(repo.calls['createIssue']!.single.take(2), ['p1', 'Leak near sink']);
  });
}
