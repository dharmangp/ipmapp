import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../materials/models/request.dart' show RequestUrgency;
import '../../projects/data/projects_repository.dart' show projectFilesBucket;
import '../../projects/logic/file_paths.dart';
import '../models/ffe_item.dart';

/// One method per FF&E RPC, named as the RPC in lower camel case.
abstract interface class FfeRepository {
  Future<List<FfeItem>> listFfe(String projectId);
  Future<bool> canEditFfe(String projectId);
  Future<String> upsertFfeItem(String projectId, Map<String, dynamic> item);
  Future<void> deleteFfeItem(String itemId);
  Future<void> setFfeStatus(String itemId, FfeStatus status);
  Future<int> importFfeItems(String projectId, List<Map<String, dynamic>> rows);

  /// Returns the id of the draft material request.
  Future<String> orderFfeItems(List<String> itemIds, {RequestUrgency urgency = RequestUrgency.normal});
  Future<List<FfeSummaryRow>> ffeSummary(String projectId);

  /// Uploads a reference image under the project's files and returns its storage path.
  Future<String> uploadFfeImage(String firmId, String projectId, Uint8List bytes, String name, String? mime);
}

final ffeRepositoryProvider = Provider<FfeRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseFfeRepository(ref.watch(supabaseClientProvider));
});

class SupabaseFfeRepository implements FfeRepository {
  SupabaseFfeRepository(this._client);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<List<FfeItem>> listFfe(String projectId) => guarded(() async {
        final rows = await _client.rpc('list_ffe', params: {'p_project_id': projectId}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) FfeItem.fromJson(r)];
      });

  @override
  Future<bool> canEditFfe(String projectId) => _rpc<bool>('can_edit_ffe', {'p_project_id': projectId});

  @override
  Future<String> upsertFfeItem(String projectId, Map<String, dynamic> item) =>
      _rpc<String>('upsert_ffe_item', {'p_project_id': projectId, 'p_item': item});

  @override
  Future<void> deleteFfeItem(String itemId) => _rpc<void>('delete_ffe_item', {'p_item_id': itemId});

  @override
  Future<void> setFfeStatus(String itemId, FfeStatus status) =>
      _rpc<void>('set_ffe_status', {'p_item_id': itemId, 'p_status': status.db});

  @override
  Future<int> importFfeItems(String projectId, List<Map<String, dynamic>> rows) =>
      _rpc<int>('import_ffe_items', {'p_project_id': projectId, 'p_rows': rows});

  @override
  Future<String> orderFfeItems(List<String> itemIds, {RequestUrgency urgency = RequestUrgency.normal}) =>
      _rpc<String>('order_ffe_items', {'p_item_ids': itemIds, 'p_urgency': urgency.db});

  @override
  Future<List<FfeSummaryRow>> ffeSummary(String projectId) => guarded(() async {
        final rows = await _client.rpc('ffe_summary', params: {'p_project_id': projectId}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) FfeSummaryRow.fromJson(r)];
      });

  @override
  Future<String> uploadFfeImage(String firmId, String projectId, Uint8List bytes, String name, String? mime) =>
      guarded(() async {
        final path = projectFilePath(firmId, projectId, _uuid.v4(), name);
        await _client.storage.from(projectFilesBucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
        return path;
      });
}

final ffeListProvider =
    FutureProvider.family<List<FfeItem>, String>((ref, projectId) => ref.watch(ffeRepositoryProvider).listFfe(projectId));

final ffeSummaryProvider = FutureProvider.family<List<FfeSummaryRow>, String>(
    (ref, projectId) => ref.watch(ffeRepositoryProvider).ffeSummary(projectId));

final canEditFfeProvider =
    FutureProvider.family<bool, String>((ref, projectId) => ref.watch(ffeRepositoryProvider).canEditFfe(projectId));
