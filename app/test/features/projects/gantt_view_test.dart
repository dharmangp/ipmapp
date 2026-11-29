import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/clock.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:ipmapp/features/projects/ui/plan/gantt_view.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeProjectsRepository repo;

  setUp(() => repo = FakeProjectsRepository());

  Future<void> pumpGantt(WidgetTester tester, ProjectDetail project) => pumpRouted(
        tester,
        initial: '/',
        size: const Size(1400, 900),
        routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: GanttView(project: project)))],
        overrides: [
          projectsRepositoryProvider.overrideWithValue(repo),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 2)),
        ],
      );

  Future<void> dragBar(WidgetTester tester, String id, double dx) async {
    final bar = find.byKey(Key('gantt.bar.$id'));
    final start = tester.getCenter(bar);
    final gesture = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 6; i++) {
      await gesture.moveTo(start + Offset(dx * i / 6, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('dragging a bar 3 days later reschedules it', (tester) async {
    await pumpGantt(tester, fakeDetail());
    await dragBar(tester, 'a3', 72);
    expect(repo.calls['reschedule']!.single, ['a3', DateTime(2026, 12, 6), DateTime(2026, 12, 9)]);
  });

  testWidgets('read-only when the user cannot manage the project', (tester) async {
    await pumpGantt(tester, fakeDetail(canManage: false));
    await dragBar(tester, 'a3', 72);
    expect(repo.count('reschedule'), 0);
  });
}
