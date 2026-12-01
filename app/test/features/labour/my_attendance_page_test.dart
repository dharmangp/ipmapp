import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/labour/data/labour_repository.dart';
import 'package:ipmapp/features/labour/logic/punch_queue.dart';
import 'package:ipmapp/features/labour/models/labour.dart';
import 'package:ipmapp/features/labour/state/labour_providers.dart';
import 'package:ipmapp/features/labour/ui/my_attendance_page.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_labour_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

class _Pickers extends Pickers {
  @override
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async =>
      [PickedFile(name: 'p.jpg', bytes: Uint8List.fromList([1]), mime: 'image/jpeg')];
}

class _Location implements LocationSource {
  _Location(this.fix);
  final (double, double)? fix;
  @override
  Future<(double, double)?> current() async => fix;
}

const site = (19.1, 72.85);

Future<(FakeLabourRepository, PunchQueue)> pumpMine(WidgetTester tester,
    {bool contractor = false,
    bool punchedIn = false,
    (double, double)? fix = (19.10009, 72.85),
    int queued = 0,
    bool offlineStart = false,
    MemoryLabourCache? cache}) async {
  final repo = FakeLabourRepository();
  repo.results['myLabourProfile'] = () async => LabourProfile(
      workerId: contractor ? null : 'w1', contractorId: contractor ? 'k1' : null, name: contractor ? 'Ganesh' : 'Ramesh');
  repo.results['myAttendance'] = () async => MyAttendance(
        workerId: contractor ? null : 'w1',
        contractorId: contractor ? 'k1' : null,
        days: [DaySummary(date: DateTime(2026, 11, 2), dayType: AttendanceDayType.present)],
        openPunch: punchedIn ? OpenPunch(id: 'open', at: DateTime(2026, 11, 29, 9), projectId: 'p1') : null,
        earnedPaise: 335000,
        advancePaise: 165000,
      );
  repo.results['recordPunch'] = () async => 'ok';
  if (offlineStart) {
    repo.failNext['myLabourProfile'] = const AppException(AppErrorCode.network);
    repo.failNext['myAttendance'] = const AppException(AppErrorCode.network);
  }
  final queue = PunchQueue(repo, MemoryQueueStore());
  for (var i = 0; i < queued; i++) {
    await queue.enqueue(PendingPunch(id: 'q$i', firmId: 'f1', json: const {}, photos: const [], queuedAt: DateTime(2026)));
  }
  if (queued > 0) repo.failNext['recordPunch'] = const AppException(AppErrorCode.network);
  final projects = FakeProjectsRepository()
    ..projects = [fakeSummary('p1', 'Sharma Residence')]
    ..detail = ProjectDetail(
      id: 'p1',
      firmId: 'f1',
      name: 'Sharma Residence',
      status: ProjectStatus.active,
      details: ProjectDetails(startDate: DateTime(2026, 12, 1), lat: site.$1, lng: site.$2, geofenceM: 70),
      pctComplete: 0,
      health: Health.green,
      canManage: false,
      members: const [],
      phases: const [],
    );
  await pumpRouted(tester,
      initial: '/me/attendance',
      routes: [GoRoute(path: '/me/attendance', builder: (_, _) => const MyAttendancePage())],
      overrides: [
        ...signedInOverrides(roles: [contractor ? AppRole.contractor : AppRole.labour], permissions: const {}),
        labourRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(projects),
        punchQueueProvider.overrideWithValue(queue),
        pickersProvider.overrideWithValue(_Pickers()),
        locationSourceProvider.overrideWithValue(_Location(fix)),
        labourCacheProvider.overrideWithValue(cache ?? MemoryLabourCache()),
      ]);
  return (repo, queue);
}

FilledButton confirm(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(const Key('punch.confirm')));

void main() {
  testWidgets('punch in near the site with a selfie', (tester) async {
    final (repo, _) = await pumpMine(tester);
    expect(find.text('₹3,350'), findsOneWidget);
    await tester.tap(find.byKey(const Key('punch.in')));
    await tester.pumpAndSettle();
    expect(confirm(tester).onPressed, isNull); // selfie first
    await tester.tap(find.byKey(const Key('punch.photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('punch.confirm')));
    await tester.pumpAndSettle();
    final sent = repo.last('recordPunch')[0] as Map;
    expect(sent['kind'], 'in');
    expect(sent['project_id'], 'p1');
    expect(sent['photo_paths'], hasLength(1));
  });

  testWidgets('500 m away: a 10 second countdown before punching anyway', (tester) async {
    await pumpMine(tester, fix: (19.1045, 72.85));
    await tester.tap(find.byKey(const Key('punch.in')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('punch.photo')));
    await tester.pumpAndSettle();
    expect(find.text("You're 500 m from the site."), findsOneWidget);
    expect(confirm(tester).onPressed, isNull);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(confirm(tester).onPressed, isNotNull);
  });

  testWidgets('a contractor gives a headcount', (tester) async {
    await pumpMine(tester, contractor: true);
    await tester.tap(find.byKey(const Key('punch.in')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('punch.photo')));
    await tester.pumpAndSettle();
    expect(confirm(tester).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('punch.headcount')), '8');
    await tester.pump();
    expect(confirm(tester).onPressed, isNotNull);
  });

  testWidgets('punched in: punch out needs a work photo', (tester) async {
    await pumpMine(tester, punchedIn: true);
    expect(find.byKey(const Key('punch.in')), findsNothing);
    await tester.tap(find.byKey(const Key('punch.out')));
    await tester.pumpAndSettle();
    expect(confirm(tester).onPressed, isNull);
    await tester.tap(find.byKey(const Key('punch.photo')));
    await tester.pumpAndSettle();
    expect(confirm(tester).onPressed, isNotNull);
  });

  testWidgets('shows punches waiting to sync', (tester) async {
    await pumpMine(tester, queued: 2);
    expect(find.text('Waiting to sync: 2'), findsOneWidget);
  });

  testWidgets('Review C2: opening with no signal shows the punch button from the last known state', (tester) async {
    final cache = MemoryLabourCache();
    await cache.write('profile.f1', const LabourProfile(workerId: 'w1', name: 'Ramesh').toJson());
    await cache.write('attendance.f1', MyAttendance(workerId: 'w1', days: const []).toJson());
    await pumpMine(tester, offlineStart: true, cache: cache);
    expect(find.byKey(const Key('punch.in')), findsOneWidget);
  });

  testWidgets('Review C2: after an offline punch-in the screen offers punch out', (tester) async {
    final (repo, _) = await pumpMine(tester);
    repo.failNext['recordPunch'] = const AppException(AppErrorCode.network);
    await tester.tap(find.byKey(const Key('punch.in')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('punch.photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('punch.confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('punch.out')), findsOneWidget);
    expect(find.text('Waiting to sync: 1'), findsOneWidget);
  });
}
