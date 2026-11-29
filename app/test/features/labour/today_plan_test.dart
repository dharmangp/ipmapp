import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/labour/data/labour_repository.dart';
import 'package:ipmapp/features/labour/models/labour.dart';
import 'package:ipmapp/features/labour/ui/plan_tab.dart';
import 'package:ipmapp/features/labour/ui/today_tab.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_labour_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

final today = DateTime(2026, 11, 29);

Future<FakeLabourRepository> pumpTab(WidgetTester tester, Widget tab) async {
  final repo = FakeLabourRepository();
  repo.results['attendanceBoard'] = () async => [
        BoardRow(
          workerId: 'w1',
          name: 'Ramesh',
          punches: [BoardPunch(id: 'pu1', kind: PunchKind.punchIn, at: DateTime(2026, 11, 29, 9), offSite: true, distanceM: 480)],
        ),
      ];
  repo.results['listPeople'] = () async => <Person>[
        const Worker(id: 'w1', name: 'Ramesh', payType: PayType.daily),
        const Worker(id: 'w3', name: 'Mohan', payType: PayType.daily),
      ];
  repo.results['dayPlan'] = () async => <PlanEntry>[];
  repo.results['planConflicts'] = () async =>
      [const PlanConflict(workerId: 'w1', name: 'Ramesh', projectNames: ['Kapoor Villa', 'Sharma Residence'])];
  await pumpRouted(tester,
      initial: '/t',
      routes: [GoRoute(path: '/t', builder: (_, _) => Scaffold(body: tab))],
      overrides: [
        ...signedInOverrides(permissions: const {'attendance.mark', 'attendance.correct', 'plan.manage'}),
        labourRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(
            FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence'), fakeSummary('p2', 'Kapoor Villa')]),
      ]);
  return repo;
}

void main() {
  testWidgets('the board flags an off-site punch', (tester) async {
    await pumpTab(tester, TodayTab(initialDate: today));
    expect(find.text('Ramesh'), findsOneWidget);
    expect(find.text('Off-site 480 m'), findsOneWidget);
  });

  testWidgets('a correction needs a reason', (tester) async {
    final repo = await pumpTab(tester, TodayTab(initialDate: today));
    await tester.tap(find.byKey(const Key('board.correct.w1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('correct.save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('correct.reason')), 'Forgot');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('correct.save')));
    await tester.pumpAndSettle();
    expect(repo.last('correctAttendance').take(6), ['w1', null, today, AttendanceDayType.present, 'Forgot', 0.0]);
  });

  testWidgets('crew marking needs a group photo', (tester) async {
    await pumpTab(tester, TodayTab(initialDate: today));
    await tester.tap(find.byKey(const Key('today.crew')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('crew.worker.w3')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('crew.save'))).onPressed, isNull);
  });

  testWidgets('double bookings show a banner', (tester) async {
    await pumpTab(tester, PlanTab(initialDate: today));
    expect(find.text('Ramesh is booked at Kapoor Villa and Sharma Residence'), findsOneWidget);
  });
}
