import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../models/report.dart';

/// One method per report and dashboard RPC, named as the RPC in lower camel case.
abstract interface class ReportsRepository {
  /// [projectId] is needed for the DPR kind; [from]–[to] is the range (the DPR uses [from]).
  Future<ReportTable> reportTable(String firmId, ReportKind kind, String? projectId, DateTime from, DateTime to);
  Future<String> upsertReportSchedule(String firmId, ReportSchedule schedule);
  Future<void> deleteReportSchedule(String id);
  Future<List<ReportSchedule>> listReportSchedules(String firmId);
  Future<Dashboard> dashboard(String firmId);
}

final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseReportsRepository(ref.watch(supabaseClientProvider));
});

class SupabaseReportsRepository implements ReportsRepository {
  SupabaseReportsRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<ReportTable> reportTable(String firmId, ReportKind kind, String? projectId, DateTime from, DateTime to) async =>
      ReportTable.fromJson(await _rpc<Map<String, dynamic>>('report_table', {
        'p_firm': firmId,
        'p_kind': kind.db,
        'p_project': projectId,
        'p_from': dbDay(from),
        'p_to': dbDay(to),
      }));

  @override
  Future<String> upsertReportSchedule(String firmId, ReportSchedule schedule) =>
      _rpc('upsert_report_schedule', {'p_firm': firmId, 'p': schedule.toJson()});

  @override
  Future<void> deleteReportSchedule(String id) => _rpc('delete_report_schedule', {'p_id': id});

  @override
  Future<List<ReportSchedule>> listReportSchedules(String firmId) => guarded(() async {
        final rows = await _client.rpc('list_report_schedules', params: {'p_firm': firmId}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) ReportSchedule.fromJson(r)];
      });

  @override
  Future<Dashboard> dashboard(String firmId) async =>
      Dashboard.fromJson(await _rpc<Map<String, dynamic>>('dashboard', {'p_firm': firmId}));
}
