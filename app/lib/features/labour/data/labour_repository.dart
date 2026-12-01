import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../projects/data/projects_repository.dart' show projectFilesBucket;
import '../models/labour.dart';

/// Storage path for a punch photo: `{firmId}/attendance/{punchId}/{index}.jpg`. A retry reuses the same path.
String punchPhotoPath(String firmId, String punchId, int index) => '$firmId/attendance/$punchId/$index.jpg';

/// One method per labour RPC, named as the RPC in lower camel case.
abstract interface class LabourRepository {
  Future<String> upsertWorker(String firmId, Map<String, dynamic> worker);
  Future<String> upsertContractor(String firmId, Map<String, dynamic> contractor);
  Future<Worker> getWorker(String workerId);
  Future<List<Person>> listPeople(String firmId);
  Future<void> setHoliday(String firmId, DateTime date, String? name);
  Future<LabourProfile?> myLabourProfile(String firmId);

  Future<String> recordPunch(Map<String, Object?> punch);
  Future<String> uploadPunchPhoto(String firmId, String punchId, int index, Uint8List bytes);
  Future<int> markCrewAttendance(String projectId, List<String> workerIds, DateTime date, AttendanceDayType dayType,
      String photoPath, double? lat, double? lng);
  Future<void> confirmHeadcount(String punchId, int count);

  Future<void> correctAttendance(String? workerId, String? contractorId, DateTime date, AttendanceDayType dayType, String reason,
      {double otHours = 0, String? projectId});
  Future<void> clearAttendanceFlag(String dayId);
  Future<void> approveOt(String dayId, bool approved);
  Future<List<BoardRow>> attendanceBoard(String projectId, DateTime date);
  Future<MyAttendance> myAttendance(String firmId, DateTime month);

  Future<int> workerEarnings(String workerId, DateTime from, DateTime to);
  Future<Balance> personBalance(String? workerId, String? contractorId);
  Future<String> recordPayment(String firmId, Map<String, dynamic> payment);
  Future<String> createContractorRequest(String firmId, String projectId, int amountPaise, ContractorRequestKind kind,
      RequestStage stage, String? note);
  Future<void> decideContractorRequest(String paymentId, bool approve, String? reason);
  Future<void> markPaymentPaid(String paymentId, DateTime paidOn, PayMode mode, String? reference);
  Future<void> confirmPayment(String paymentId);

  /// Voids a payment entered by mistake.
  Future<void> rejectPayment(String paymentId, String reason);

  /// One person's days in a month (table read; RLS decides what is visible).
  Future<List<DaySummary>> personDays(String? workerId, String? contractorId, DateTime month);
  Future<String> addChowkEntry(String projectId, DateTime date, String trade, int headcount, int ratePaise, double days);
  Future<String> settleParty(String? workerId, String? contractorId, DateTime upTo, bool writeOff, String? reason,
      {String? firmId});
  Future<List<Payment>> listPayments(String firmId, String filter);

  Future<String> generateSalarySheet(String firmId, DateTime month);
  Future<void> approveSalarySheet(String sheetId);
  Future<void> markSalaryPaid(String sheetId, DateTime paidOn, PayMode mode);
  Future<SalarySheet> getSalarySheet(String sheetId);

  /// The firm's sheet for that month, or null if none was generated yet (table read).
  Future<SalarySheet?> salarySheetFor(String firmId, DateTime month);

  Future<int> setDayPlan(String firmId, DateTime date, String projectId, List<Map<String, Object?>> entries);
  Future<List<PlanEntry>> dayPlan(String firmId, DateTime date);
  Future<List<PlanConflict>> planConflicts(String firmId, DateTime date);

  /// Off-site punches today, unconfirmed missed punch-outs in the last 7 days, double bookings tomorrow.
  Future<LabourAlerts> labourAlerts(String firmId);
}

final labourRepositoryProvider = Provider<LabourRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseLabourRepository(ref.watch(supabaseClientProvider));
});

class SupabaseLabourRepository implements LabourRepository {
  SupabaseLabourRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  Future<List<T>> _rows<T>(String fn, Map<String, dynamic> params, T Function(Map<String, dynamic>) parse) =>
      guarded(() async {
        final rows = await _client.rpc(fn, params: params) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) parse(r)];
      });

  @override
  Future<String> upsertWorker(String firmId, Map<String, dynamic> worker) =>
      _rpc('upsert_worker', {'p_firm': firmId, 'p_worker': worker});

  @override
  Future<String> upsertContractor(String firmId, Map<String, dynamic> contractor) =>
      _rpc('upsert_contractor', {'p_firm': firmId, 'p_contractor': contractor});

  @override
  Future<Worker> getWorker(String workerId) => guarded(() async =>
      Worker.fromJson(await _client.rpc('get_worker', params: {'p_worker': workerId}) as Map<String, dynamic>));

  @override
  Future<List<Person>> listPeople(String firmId) => _rows('list_people', {'p_firm': firmId}, Person.fromJson);

  @override
  Future<void> setHoliday(String firmId, DateTime date, String? name) =>
      _rpc('set_holiday', {'p_firm': firmId, 'p_date': dbDay(date), 'p_name': name});

  @override
  Future<LabourProfile?> myLabourProfile(String firmId) => guarded(() async {
        final j = await _client.rpc('my_labour_profile', params: {'p_firm': firmId});
        return j == null ? null : LabourProfile.fromJson(j as Map<String, dynamic>);
      });

  @override
  Future<String> recordPunch(Map<String, Object?> punch) => _rpc('record_punch', {'p_punch': punch});

  @override
  Future<String> uploadPunchPhoto(String firmId, String punchId, int index, Uint8List bytes) => guarded(() async {
        final path = punchPhotoPath(firmId, punchId, index);
        try {
          await _client.storage
              .from(projectFilesBucket)
              .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
        } on StorageException catch (e) {
          // A retry after a lost response: the object is already there.
          if (e.statusCode != '409' && !e.message.toLowerCase().contains('exists')) rethrow;
        }
        return path;
      });

  @override
  Future<int> markCrewAttendance(String projectId, List<String> workerIds, DateTime date, AttendanceDayType dayType,
          String photoPath, double? lat, double? lng) =>
      _rpc('mark_crew_attendance', {
        'p_project': projectId,
        'p_worker_ids': workerIds,
        'p_date': dbDay(date),
        'p_day_type': dayType.db,
        'p_photo_path': photoPath,
        'p_lat': lat,
        'p_lng': lng,
      });

  @override
  Future<void> confirmHeadcount(String punchId, int count) =>
      _rpc('confirm_headcount', {'p_punch': punchId, 'p_count': count});

  @override
  Future<void> correctAttendance(String? workerId, String? contractorId, DateTime date, AttendanceDayType dayType, String reason,
          {double otHours = 0, String? projectId}) =>
      _rpc('correct_attendance', {
        'p_worker': workerId,
        'p_contractor': contractorId,
        'p_date': dbDay(date),
        'p_day_type': dayType.db,
        'p_reason': reason,
        'p_ot_hours': otHours,
        'p_project': projectId,
      });

  @override
  Future<void> clearAttendanceFlag(String dayId) => _rpc('clear_attendance_flag', {'p_day': dayId});

  @override
  Future<void> approveOt(String dayId, bool approved) => _rpc('approve_ot', {'p_day': dayId, 'p_approved': approved});

  @override
  Future<List<BoardRow>> attendanceBoard(String projectId, DateTime date) =>
      _rows('attendance_board', {'p_project': projectId, 'p_date': dbDay(date)}, BoardRow.fromJson);

  @override
  Future<MyAttendance> myAttendance(String firmId, DateTime month) => guarded(() async => MyAttendance.fromJson(
      await _client.rpc('my_attendance', params: {'p_firm': firmId, 'p_month': dbDay(month)}) as Map<String, dynamic>));

  @override
  Future<int> workerEarnings(String workerId, DateTime from, DateTime to) =>
      _rpc('worker_earnings', {'p_worker': workerId, 'p_from': dbDay(from), 'p_to': dbDay(to)});

  @override
  Future<Balance> personBalance(String? workerId, String? contractorId) => guarded(() async {
        final rows = await _client.rpc('person_balance', params: {'p_worker': workerId, 'p_contractor': contractorId}) as List;
        return Balance.fromJson(rows.first as Map<String, dynamic>);
      });

  @override
  Future<String> recordPayment(String firmId, Map<String, dynamic> payment) =>
      _rpc('record_payment', {'p_firm': firmId, 'p_payment': payment});

  @override
  Future<String> createContractorRequest(String firmId, String projectId, int amountPaise, ContractorRequestKind kind,
          RequestStage stage, String? note) =>
      _rpc('create_contractor_request', {
        'p_firm': firmId,
        'p_project': projectId,
        'p_amount': amountPaise,
        'p_kind': kind.db,
        'p_stage': stage.db,
        'p_note': note,
      });

  @override
  Future<void> decideContractorRequest(String paymentId, bool approve, String? reason) =>
      _rpc('decide_contractor_request', {'p_payment': paymentId, 'p_approve': approve, 'p_reason': reason});

  @override
  Future<void> markPaymentPaid(String paymentId, DateTime paidOn, PayMode mode, String? reference) => _rpc('mark_payment_paid',
      {'p_payment': paymentId, 'p_paid_on': dbDay(paidOn), 'p_mode': mode.db, 'p_reference': reference});

  @override
  Future<void> confirmPayment(String paymentId) => _rpc('confirm_payment', {'p_payment': paymentId});

  @override
  Future<void> rejectPayment(String paymentId, String reason) =>
      _rpc('reject_payment', {'p_payment': paymentId, 'p_reason': reason});

  @override
  Future<List<DaySummary>> personDays(String? workerId, String? contractorId, DateTime month) => guarded(() async {
        final start = DateTime(month.year, month.month);
        final end = DateTime(month.year, month.month + 1);
        var q = _client.from('attendance_days').select('date, day_type, project_id, flagged');
        q = workerId != null ? q.eq('worker_id', workerId) : q.eq('contractor_id', contractorId!);
        final rows = await q.gte('date', dbDay(start)).lt('date', dbDay(end)).order('date', ascending: true);
        return [for (final r in rows) DaySummary.fromJson(r)];
      });

  @override
  Future<String> addChowkEntry(String projectId, DateTime date, String trade, int headcount, int ratePaise, double days) =>
      _rpc('add_chowk_entry', {
        'p_project': projectId,
        'p_date': dbDay(date),
        'p_trade': trade,
        'p_headcount': headcount,
        'p_rate': ratePaise,
        'p_days': days,
      });

  @override
  Future<String> settleParty(String? workerId, String? contractorId, DateTime upTo, bool writeOff, String? reason,
          {String? firmId}) =>
      _rpc('settle_party', {
        'p_worker': workerId,
        'p_contractor': contractorId,
        'p_up_to': dbDay(upTo),
        'p_write_off': writeOff,
        'p_reason': reason,
        'p_firm': firmId,
      });

  @override
  Future<List<Payment>> listPayments(String firmId, String filter) =>
      _rows('list_payments', {'p_firm': firmId, 'p_filter': filter}, Payment.fromJson);

  @override
  Future<String> generateSalarySheet(String firmId, DateTime month) =>
      _rpc('generate_salary_sheet', {'p_firm': firmId, 'p_month': dbDay(month)});

  @override
  Future<void> approveSalarySheet(String sheetId) => _rpc('approve_salary_sheet', {'p_sheet': sheetId});

  @override
  Future<void> markSalaryPaid(String sheetId, DateTime paidOn, PayMode mode) =>
      _rpc('mark_salary_paid', {'p_sheet': sheetId, 'p_paid_on': dbDay(paidOn), 'p_mode': mode.db});

  @override
  Future<SalarySheet> getSalarySheet(String sheetId) => guarded(() async =>
      SalarySheet.fromJson(await _client.rpc('get_salary_sheet', params: {'p_sheet': sheetId}) as Map<String, dynamic>));

  @override
  Future<SalarySheet?> salarySheetFor(String firmId, DateTime month) => guarded(() async {
        final row = await _client
            .from('salary_sheets')
            .select('id')
            .eq('firm_id', firmId)
            .eq('month', dbDay(DateTime(month.year, month.month)))
            .maybeSingle();
        return row == null ? null : await getSalarySheet(row['id'] as String);
      });

  @override
  Future<int> setDayPlan(String firmId, DateTime date, String projectId, List<Map<String, Object?>> entries) =>
      _rpc('set_day_plan', {'p_firm': firmId, 'p_date': dbDay(date), 'p_project': projectId, 'p_entries': entries});

  @override
  Future<List<PlanEntry>> dayPlan(String firmId, DateTime date) =>
      _rows('day_plan', {'p_firm': firmId, 'p_date': dbDay(date)}, PlanEntry.fromJson);

  @override
  Future<List<PlanConflict>> planConflicts(String firmId, DateTime date) =>
      _rows('plan_conflicts', {'p_firm': firmId, 'p_date': dbDay(date)}, PlanConflict.fromJson);

  @override
  Future<LabourAlerts> labourAlerts(String firmId) => guarded(() async {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final offSite = await _client
            .from('punches')
            .select('id')
            .eq('firm_id', firmId)
            .eq('off_site', true)
            .gte('at', today.toUtc().toIso8601String());
        final missed = await _client
            .from('attendance_days')
            .select('id')
            .eq('firm_id', firmId)
            .eq('day_type', 'missed_punch_out')
            .eq('set_by_office', false)
            .gte('date', dbDay(today.subtract(const Duration(days: 7))));
        final conflicts = await planConflicts(firmId, today.add(const Duration(days: 1)));
        return LabourAlerts(
            offSiteToday: (offSite as List).length,
            missedPunchOuts: (missed as List).length,
            doubleBookingsTomorrow: conflicts.length);
      });
}
