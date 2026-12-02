import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../models/tally.dart';

/// One method per Tally RPC, named as the RPC in lower camel case.
abstract interface class TallyRepository {
  Future<TallyData> tallyVouchers(String firmId, TallyVoucherType type, DateTime from, DateTime to, bool includeExported);
  Future<List<TallyLedger>> listTallyLedgers(String firmId);

  /// An empty [name] removes the mapping.
  Future<void> setTallyLedger(String firmId, String kind, String? sourceId, String name);

  /// [items]: [{source_table, source_id}]. Returns how many were logged and skipped.
  Future<({int logged, int skipped})> recordTallyExport(
      String firmId, TallyVoucherType type, DateTime from, DateTime to, List<Map<String, String>> items);
  Future<List<TallyExportLog>> listTallyExports(String firmId);
}

final tallyRepositoryProvider = Provider<TallyRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseTallyRepository(ref.watch(supabaseClientProvider));
});

class SupabaseTallyRepository implements TallyRepository {
  SupabaseTallyRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<TallyData> tallyVouchers(String firmId, TallyVoucherType type, DateTime from, DateTime to, bool includeExported) async =>
      TallyData.fromJson(await _rpc<Map<String, dynamic>>('tally_vouchers', {
        'p_firm': firmId,
        'p_type': type.db,
        'p_from': dbDay(from),
        'p_to': dbDay(to),
        'p_include_exported': includeExported,
      }));

  @override
  Future<List<TallyLedger>> listTallyLedgers(String firmId) => guarded(() async {
        final rows = await _client.rpc('list_tally_ledgers', params: {'p_firm': firmId}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) TallyLedger.fromJson(r)];
      });

  @override
  Future<void> setTallyLedger(String firmId, String kind, String? sourceId, String name) =>
      _rpc('set_tally_ledger', {'p_firm': firmId, 'p_kind': kind, 'p_source': sourceId, 'p_name': name});

  @override
  Future<({int logged, int skipped})> recordTallyExport(
      String firmId, TallyVoucherType type, DateTime from, DateTime to, List<Map<String, String>> items) async {
    final r = await _rpc<Map<String, dynamic>>('record_tally_export',
        {'p_firm': firmId, 'p_type': type.db, 'p_from': dbDay(from), 'p_to': dbDay(to), 'p_items': items});
    return (logged: (r['logged'] as num).toInt(), skipped: (r['skipped'] as num).toInt());
  }

  @override
  Future<List<TallyExportLog>> listTallyExports(String firmId) => guarded(() async {
        final rows = await _client.rpc('list_tally_exports', params: {'p_firm': firmId}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) TallyExportLog.fromJson(r)];
      });
}
