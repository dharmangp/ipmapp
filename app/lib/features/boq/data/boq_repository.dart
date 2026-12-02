import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../models/boq.dart';

/// One method per BOQ RPC, named as the RPC in lower camel case.
abstract interface class BoqRepository {
  /// [p]: target {kind: activity | phase | new_phase, id?}, lines [{code, item, category, description, room, unit, qty,
  /// rate_paise?, amount_paise?}].
  Future<BoqImportResult> importBoq(String projectId, Map<String, dynamic> p);
  Future<String> recordMbEntry(String lineId, DateTime date, double qty, String? note);
  Future<void> deleteMbEntry(String entryId);

  /// [p]: title?, description, qty_change, amount_paise?. Returns the draft variation's id.
  Future<String> recordChangeOrder(String lineId, Map<String, dynamic> p);
  Future<BoqSummary> boqSummary(String projectId);
  Future<List<MbEntry>> listMbEntries(String lineId);

  /// [p]: lines [{boq_line_id, qty, gst_rate}]. Returns the invoice draft's id.
  Future<String> createRunningBill(String projectId, Map<String, dynamic> p);
}

final boqRepositoryProvider = Provider<BoqRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseBoqRepository(ref.watch(supabaseClientProvider));
});

class SupabaseBoqRepository implements BoqRepository {
  SupabaseBoqRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<BoqImportResult> importBoq(String projectId, Map<String, dynamic> p) async =>
      BoqImportResult.fromJson(await _rpc<Map<String, dynamic>>('import_boq', {'p_project': projectId, 'p': p}));

  @override
  Future<String> recordMbEntry(String lineId, DateTime date, double qty, String? note) =>
      _rpc('record_mb_entry', {'p_line': lineId, 'p_date': dbDay(date), 'p_qty': qty, 'p_note': note});

  @override
  Future<void> deleteMbEntry(String entryId) => _rpc('delete_mb_entry', {'p_entry': entryId});

  @override
  Future<String> recordChangeOrder(String lineId, Map<String, dynamic> p) => _rpc('record_change_order', {'p_line': lineId, 'p': p});

  @override
  Future<BoqSummary> boqSummary(String projectId) async =>
      BoqSummary.fromJson(await _rpc<Map<String, dynamic>>('boq_summary', {'p_project': projectId}));

  @override
  Future<List<MbEntry>> listMbEntries(String lineId) => guarded(() async {
        final rows = await _client.rpc('list_mb_entries', params: {'p_line': lineId}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) MbEntry.fromJson(r)];
      });

  @override
  Future<String> createRunningBill(String projectId, Map<String, dynamic> p) =>
      _rpc('create_running_bill', {'p_project': projectId, 'p': p});
}
