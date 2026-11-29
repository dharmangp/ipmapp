import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/clock.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/activity.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:ipmapp/features/projects/ui/plan/checklist_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeProjectsRepository repo;

  setUp(() => repo = FakeProjectsRepository());

  Future<void> pumpChecklist(WidgetTester tester, ProjectDetail project) => pumpRouted(
        tester,
        initial: '/',
        size: const Size(800, 1400),
        routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: ChecklistView(project: project)))],
        overrides: [
          projectsRepositoryProvider.overrideWithValue(repo),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 10, 9)),
        ],
      );

  testWidgets('phase header counts finished activities; overdue is flagged', (tester) async {
    await pumpChecklist(tester, fakeDetail());
    expect(find.textContaining('1/2'), findsOneWidget, reason: 'phase 1: activity 1 done of 2');
    expect(find.descendant(of: find.byKey(const Key('activity.a3')), matching: find.text('Overdue')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('activity.a4')), matching: find.text('Overdue')), findsNothing);
  });

  testWidgets('marking an activity Done logs progress at 100%', (tester) async {
    await pumpChecklist(tester, fakeDetail());
    await tester.tap(find.byKey(const Key('activity.a4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('progress.status.done')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('progress.save')));
    await tester.pumpAndSettle();
    expect(repo.calls['logProgress']!.single, ['a4', ActivityStatus.done, 100, '']);
  });

  testWidgets('the snag rule is explained on Snag Rectification', (tester) async {
    repo.throwOn['logProgress'] = const AppException(AppErrorCode.openSnags);
    final project = fakeDetail(phases: [
      Phase(id: 'ph5', name: 'Handover', position: 5, activities: [
        fakeActivity('a28', '28', phaseId: 'ph5', kind: ActivityKind.snagRectification, start: DateTime(2027, 1, 20)),
      ]),
    ]);
    await pumpChecklist(tester, project);
    await tester.tap(find.byKey(const Key('activity.a28')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('progress.status.done')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('progress.save')));
    await tester.pumpAndSettle();
    expect(find.text('Close every open snag before finishing Snag Rectification.'), findsOneWidget);
  });

  testWidgets('Skipped is offered only for optional activities, to managers', (tester) async {
    await pumpChecklist(tester, fakeDetail());
    await tester.tap(find.byKey(const Key('activity.a4')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('progress.status.skipped')), findsNothing);
    await tester.tap(find.byKey(const Key('progress.cancel')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('activity.a11')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('progress.status.skipped')), findsOneWidget);
  });
}
