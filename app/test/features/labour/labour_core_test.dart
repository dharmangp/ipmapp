import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/labour/logic/geo.dart';
import 'package:ipmapp/features/labour/logic/punch_queue.dart';
import 'package:ipmapp/features/labour/models/labour.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_labour_repository.dart';

PendingPunch punch(String id) => PendingPunch(
      id: id,
      firmId: 'f1',
      json: {'id': id, 'firm_id': 'f1', 'project_id': 'p1', 'kind': 'in', 'at': '2026-12-01T09:00:00Z'},
      photos: [Uint8List.fromList([1, 2, 3])],
      queuedAt: DateTime(2026, 12, 1, 9),
    );

void main() {
  test('distanceMetres is haversine', () {
    expect(distanceMetres(19.1, 72.85, 19.1045, 72.85), closeTo(500, 5));
    expect(distanceMetres(19.1, 72.85, 19.1, 72.85), 0);
  });

  test('day units follow the pay type', () {
    expect(AttendanceDayType.weekOff.unitsFor(PayType.daily), 0);
    expect(AttendanceDayType.weekOff.unitsFor(PayType.monthly), 1);
    expect(AttendanceDayType.present15.unitsFor(PayType.daily), 1.5);
    expect(AttendanceDayType.fromDb('missed_punch_out'), AttendanceDayType.missedPunchOut);
  });

  test('MyAttendance reads days, open punch and money', () {
    final m = MyAttendance.fromJson({
      'worker_id': 'w1', 'contractor_id': null,
      'days': [
        {'date': '2026-11-02', 'day_type': 'present', 'project_id': 'p1', 'flagged': false},
      ],
      'open_punch': {'id': 'pu1', 'at': '2026-11-29T03:30:00Z', 'project_id': 'p1'},
      'earned_paise': 335000, 'paid_paise': 0, 'in_process_paise': 500000, 'advance_paise': 165000,
    });
    expect(m.days.single.dayType, AttendanceDayType.present);
    expect(m.openPunch!.projectId, 'p1');
    expect(m.advancePaise, 165000);
    expect(m.isContractor, isFalse);
  });

  test('new error codes map', () {
    for (final c in ['period_settled', 'advance_limit', 'already_punched_in', 'not_punched_in', 'invalid_time']) {
      expect(appErrorFrom(PostgrestException(message: c)).serverCode, c);
    }
  });

  group('PunchQueue', () {
    test('Review Focus #1: a network failure keeps the punch; the retry sends the same id once', () async {
      final repo = FakeLabourRepository()
        ..failNext['recordPunch'] = const AppException(AppErrorCode.network)
        ..results['recordPunch'] = () async => 'pu1';
      final queue = PunchQueue(repo, MemoryQueueStore());
      await queue.enqueue(punch('pu1'));
      expect(await queue.flush(), 0);
      expect(await queue.pendingCount(), 1);
      expect(await queue.flush(), 1);
      expect(await queue.pendingCount(), 0);
      expect(repo.calls['recordPunch']!.map((a) => (a[0] as Map)['id']), ['pu1', 'pu1']);
      expect((repo.calls['recordPunch']!.last[0] as Map)['photo_paths'], ['f1/attendance/pu1/0.jpg']);
      expect(repo.calls['uploadPunchPhoto']!.map((a) => a[1]).toSet(), {'pu1'});
    });

    test('Review C1: a punch queued while a flush is running is kept', () async {
      final gate = Completer<void>();
      final repo = FakeLabourRepository();
      repo.results['recordPunch'] = () async => 'ok';
      repo.beforeUpload = () => gate.future;
      final queue = PunchQueue(repo, MemoryQueueStore());
      await queue.enqueue(punch('in1'));
      final running = queue.flush();
      await Future<void>.delayed(Duration.zero);
      await queue.enqueue(punch('out1'));
      gate.complete();
      expect(await running, 1);
      expect(await queue.pendingCount(), 1, reason: 'the punch-out queued mid-flush must not be lost');
    });

        test('a refusal moves the punch to failed with its code', () async {
      final repo = FakeLabourRepository()..failNext['recordPunch'] = const AppException(AppErrorCode.notPunchedIn);
      final queue = PunchQueue(repo, MemoryQueueStore());
      await queue.enqueue(punch('pu2'));
      expect(await queue.flush(), 0);
      expect(await queue.pendingCount(), 0);
      expect((await queue.failed()).single.error, AppErrorCode.notPunchedIn);
    });
  });
}
