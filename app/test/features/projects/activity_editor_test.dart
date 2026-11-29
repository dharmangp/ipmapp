import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/clock.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/activity.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:ipmapp/features/projects/ui/plan/activity_editor_sheet.dart';
import 'package:ipmapp/features/projects/ui/plan/checklist_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeProjectsRepository repo;
  late ProjectDetail project;

  setUp(() {
    repo = FakeProjectsRepository();
    project = fakeDetail(phases: [
      Phase(id: 'ph1', name: 'Phase one', position: 1, activities: [
        fakeActivity('a1', '1'),
        fakeActivity('a3', '3', start: DateTime(2026, 12, 3), days: 4, dependsOn: const ['a1']),
      ]),
      Phase(id: 'ph3', name: 'Carpentry', position: 3, activities: [
        fakeActivity('a17', '17', phaseId: 'ph3', start: DateTime(2026, 12, 20)),
        fakeActivity('a31', '31', phaseId: 'ph3', parentId: 'a17', start: DateTime(2026, 12, 20), days: 1),
      ]),
      Phase(id: 'ph5', name: 'Handover', position: 5, activities: [
        fakeActivity('a28', '28', phaseId: 'ph5', kind: ActivityKind.snagRectification, start: DateTime(2027, 1, 20)),
      ]),
    ]);
  });

  Future<void> pumpEditor(WidgetTester tester, String activityId) => pumpRouted(
        tester,
        initial: '/',
        size: const Size(900, 2000),
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: SingleChildScrollView(
                child: ActivityEditorSheet(project: project, activity: project.activityById(activityId)!),
              ),
            ),
          ),
        ],
        overrides: [projectsRepositoryProvider.overrideWithValue(repo)],
      );

  Finder key(String k) => find.byKey(Key('editor.$k'));

  testWidgets('dependency picker lists every other activity, never itself', (tester) async {
    await pumpEditor(tester, 'a3');
    expect(find.byKey(const Key('editor.dep.a1')), findsOneWidget);
    expect(find.byKey(const Key('editor.dep.a17')), findsOneWidget);
    expect(find.byKey(const Key('editor.dep.a3')), findsNothing);
  });

  testWidgets('changing only the name sends only the name', (tester) async {
    await pumpEditor(tester, 'a3');
    await tester.enterText(key('name'), 'New');
    await tester.tap(key('save'));
    await tester.pumpAndSettle();
    expect(repo.calls['updateActivity']!.single, ['a3', {'name': 'New'}]);
    expect(repo.count('setDependencies'), 0);
    expect(repo.count('reschedule'), 0);
  });

  testWidgets('changing dates reschedules and reports how many moved', (tester) async {
    repo.rescheduleResult = 4;
    await pumpEditor(tester, 'a3');
    await tester.enterText(key('start'), '2026-12-05');
    await tester.enterText(key('end'), '2026-12-08');
    await tester.pump();
    await tester.tap(key('save'));
    await tester.pumpAndSettle();
    expect(repo.calls['reschedule']!.single, ['a3', DateTime(2026, 12, 5), DateTime(2026, 12, 8)]);
    expect(find.text('Moved 4 activities to keep the order.'), findsOneWidget);
  });

  testWidgets('a dependency loop is explained', (tester) async {
    repo.throwOn['setDependencies'] = const AppException(AppErrorCode.dependencyCycle);
    await pumpEditor(tester, 'a1');
    await tester.tap(find.byKey(const Key('editor.dep.a3')));
    await tester.pump();
    await tester.tap(key('save'));
    await tester.pumpAndSettle();
    expect(find.text('That would make activities wait on each other in a loop.'), findsOneWidget);
  });

  testWidgets('special activities cannot be deleted', (tester) async {
    await pumpEditor(tester, 'a28');
    expect(key('delete'), findsNothing);
  });

  testWidgets('adds a sub-task under the activity', (tester) async {
    await pumpEditor(tester, 'a17');
    await tester.enterText(key('subtaskName'), 'Kitchen shutters');
    await tester.pump();
    await tester.ensureVisible(key('addSubtask'));
    await tester.tap(key('addSubtask'));
    await tester.pumpAndSettle();
    expect(repo.calls['addActivity']!.single, ['ph3', 'Kitchen shutters', 1, 'a17']);
  });

  testWidgets('the checklist indents sub-tasks under their parent', (tester) async {
    await pumpRouted(
      tester,
      initial: '/',
      size: const Size(800, 1600),
      routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: ChecklistView(project: project)))],
      overrides: [
        projectsRepositoryProvider.overrideWithValue(repo),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 1)),
      ],
    );
    final indent = tester.widget<Padding>(find.ancestor(of: find.byKey(const Key('activity.a31')), matching: find.byType(Padding)).first);
    expect(indent.padding, const EdgeInsets.only(left: 32));
    expect(tester.getTopLeft(find.byKey(const Key('activity.a31'))).dy,
        greaterThan(tester.getTopLeft(find.byKey(const Key('activity.a17'))).dy));
  });
}
