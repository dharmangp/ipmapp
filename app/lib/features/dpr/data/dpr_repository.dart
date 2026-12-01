import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../models/dpr.dart';

/// One method per DPR RPC, named as the RPC in lower camel case.
abstract interface class DprRepository {
  Future<Dpr> getDpr(String projectId, DateTime date);
  Future<String> saveDpr(String projectId, DateTime date, DprFields fields);
  Future<void> submitDpr(String projectId, DateTime date);
  Future<void> reopenDpr(String dprId);
  Future<void> shareDpr(String dprId, bool share);

  /// Posts a stock consumption at the project, dated noon IST of [date]. Returns the movement id.
  Future<String> recordMaterialUse(String projectId, DateTime date, String itemId, double qty, String? note);
  Future<void> deleteMaterialUse(String movementId);

  /// Newest first.
  Future<List<DprListRow>> listDprs(String projectId, DateTime from, DateTime to);
}

final dprRepositoryProvider = Provider<DprRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseDprRepository(ref.watch(supabaseClientProvider));
});

class SupabaseDprRepository implements DprRepository {
  SupabaseDprRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<Dpr> getDpr(String projectId, DateTime date) async =>
      Dpr.fromJson(await _rpc<Map<String, dynamic>>('get_dpr', {'p_project': projectId, 'p_date': dbDay(date)}));

  @override
  Future<String> saveDpr(String projectId, DateTime date, DprFields fields) =>
      _rpc('save_dpr', {'p_project': projectId, 'p_date': dbDay(date), 'p': fields.toJson()});

  @override
  Future<void> submitDpr(String projectId, DateTime date) =>
      _rpc('submit_dpr', {'p_project': projectId, 'p_date': dbDay(date)});

  @override
  Future<void> reopenDpr(String dprId) => _rpc('reopen_dpr', {'p_dpr': dprId});

  @override
  Future<void> shareDpr(String dprId, bool share) => _rpc('share_dpr', {'p_dpr': dprId, 'p_share': share});

  @override
  Future<String> recordMaterialUse(String projectId, DateTime date, String itemId, double qty, String? note) =>
      _rpc('record_material_use',
          {'p_project': projectId, 'p_date': dbDay(date), 'p_item': itemId, 'p_qty': qty, 'p_note': note});

  @override
  Future<void> deleteMaterialUse(String movementId) => _rpc('delete_material_use', {'p_movement': movementId});

  @override
  Future<List<DprListRow>> listDprs(String projectId, DateTime from, DateTime to) => guarded(() async {
        final rows = await _client.rpc('list_dprs',
            params: {'p_project': projectId, 'p_from': dbDay(from), 'p_to': dbDay(to)}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) DprListRow.fromJson(r)];
      });
}
