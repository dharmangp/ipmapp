import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../projects/data/projects_repository.dart' show projectFilesBucket;
import '../models/catalog.dart';
import '../models/request.dart';
import '../models/stock.dart';

/// Storage path for a request file: `{firmId}/materials/{requestId}/{fileId}.{ext}`. Storage policies rely on it.
String requestFilePath(String firmId, String requestId, String fileId, String fileName) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot > 0 && dot < fileName.length - 1 ? fileName.substring(dot + 1).toLowerCase() : 'bin';
  return '$firmId/materials/$requestId/$fileId.$ext';
}

/// Request list filters, as `list_material_requests` takes them.
abstract final class RequestFilter {
  static const mine = 'mine';
  static const toApprove = 'to_approve';
  static const toBuy = 'to_buy';
  static const deliveries = 'deliveries';
  static const all = 'all';
}

/// One method per materials RPC, named as the RPC in lower camel case.
abstract interface class MaterialsRepository {
  Future<List<CatalogItem>> listCatalog(String firmId);
  Future<String> upsertCatalogItem(String firmId, Map<String, dynamic> item);
  Future<int> importCatalogItems(String firmId, List<Map<String, dynamic>> rows);
  Future<void> mergeCatalogItems(String keepId, List<String> mergeIds);

  Future<List<Vendor>> listVendors(String firmId);
  Future<String> upsertVendor(String firmId, Map<String, dynamic> vendor);
  Future<List<Store>> listStores(String firmId);
  Future<String> upsertStore(String firmId, Map<String, dynamic> store);

  Future<String> createMaterialRequest(String firmId, StockLocation location, RequestKind kind, RequestUrgency urgency,
      List<LineInput> lines, String? remarks,
      {String? activityId});
  Future<void> updateRequestDraft(String requestId, RequestUrgency urgency, List<LineInput> lines, String? remarks);
  Future<void> submitRequest(String requestId);
  Future<void> approveRequest(String requestId, Map<String, String> rateMarks);
  Future<void> rejectRequest(String requestId, String reason);
  Future<void> assignPurchase(String requestId, String riderId, Map<String, String> lineVendors);
  Future<void> markPickedUp(String requestId);

  /// Returns the id of the balance draft when something did not arrive.
  Future<String?> recordDelivery(String requestId, Map<String, DeliveryInput> lines);
  Future<void> recordBill(String requestId, BillType billType, PaymentMode paymentMode);
  Future<void> verifyRequest(String requestId);
  Future<void> cancelRequest(String requestId);
  Future<RequestFile> uploadRequestFile(
      String firmId, String requestId, Uint8List bytes, String name, String? mime, RequestFileKind kind);
  Future<List<RecentOrder>> recentItemOrders(StockLocation location, List<String> itemIds);
  Future<List<MaterialRequestSummary>> listMaterialRequests(String firmId, String filter);
  Future<MaterialRequest> getMaterialRequest(String requestId);

  Future<List<StockLevel>> stockLevels(StockLocation location);
  Future<List<TimelineEntry>> itemTimeline(String itemId, StockLocation location);
  Future<String> adjustStock(StockLocation location, String itemId, StockMoveKind kind, num qty, String reason);
  Future<String> createTransfer(
      String firmId, StockLocation from, StockLocation to, List<TransferLineInput> lines, String? notes);
  Future<void> pickupTransfer(String transferId, {String? riderId});
  Future<void> receiveTransfer(String transferId);
  Future<void> cancelTransfer(String transferId);
  Future<void> setStockThreshold(StockLocation location, String itemId, num? minQty);
  Future<void> setStockWatch(String itemId, bool watch);
  Future<List<LocatedStock>> myStockWatch(String firmId);
  Future<List<LocatedStock>> lowStock(String firmId);
  Future<List<MostOrderedItem>> mostOrderedItems(String firmId);
  Future<List<TransferSummary>> listTransfers(String firmId);

  /// Item ids the signed-in user watches (read from their own `stock_watch` rows).
  Future<Set<String>> watchedItemIds(String firmId);

  /// A link to view a stored file, valid for one hour.
  Future<String> signedUrl(String path);
}

final materialsRepositoryProvider = Provider<MaterialsRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseMaterialsRepository(ref.watch(supabaseClientProvider));
});

class SupabaseMaterialsRepository implements MaterialsRepository {
  SupabaseMaterialsRepository(this._client);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  Future<List<T>> _rows<T>(String fn, Map<String, dynamic> params, T Function(Map<String, dynamic>) parse) =>
      guarded(() async {
        final rows = await _client.rpc(fn, params: params) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) parse(r)];
      });

  @override
  Future<List<CatalogItem>> listCatalog(String firmId) => guarded(() async {
        final rows =
            await _client.from('catalog_items').select().eq('firm_id', firmId).eq('active', true).order('name', ascending: true);
        return [for (final r in rows) CatalogItem.fromJson(r)];
      });

  @override
  Future<String> upsertCatalogItem(String firmId, Map<String, dynamic> item) =>
      _rpc<String>('upsert_catalog_item', {'p_firm_id': firmId, 'p_item': item});

  @override
  Future<int> importCatalogItems(String firmId, List<Map<String, dynamic>> rows) =>
      _rpc<int>('import_catalog_items', {'p_firm_id': firmId, 'p_rows': rows});

  @override
  Future<void> mergeCatalogItems(String keepId, List<String> mergeIds) =>
      _rpc<void>('merge_catalog_items', {'p_keep_id': keepId, 'p_merge_ids': mergeIds});

  @override
  Future<List<Vendor>> listVendors(String firmId) => guarded(() async {
        final rows = await _client.from('vendors').select().eq('firm_id', firmId).order('name', ascending: true);
        return [for (final r in rows) Vendor.fromJson(r)];
      });

  @override
  Future<String> upsertVendor(String firmId, Map<String, dynamic> vendor) =>
      _rpc<String>('upsert_vendor', {'p_firm_id': firmId, 'p_vendor': vendor});

  @override
  Future<List<Store>> listStores(String firmId) => guarded(() async {
        final rows = await _client.from('stores').select().eq('firm_id', firmId).order('name', ascending: true);
        return [for (final r in rows) Store.fromJson(r)];
      });

  @override
  Future<String> upsertStore(String firmId, Map<String, dynamic> store) =>
      _rpc<String>('upsert_store', {'p_firm_id': firmId, 'p_store': store});

  @override
  Future<String> createMaterialRequest(String firmId, StockLocation location, RequestKind kind, RequestUrgency urgency,
          List<LineInput> lines, String? remarks,
          {String? activityId}) =>
      _rpc<String>('create_material_request', {
        'p_firm_id': firmId,
        'p_location': location.toJson(),
        'p_kind': kind.db,
        'p_urgency': urgency.db,
        'p_lines': [for (final l in lines) l.toJson()],
        'p_remarks': remarks,
        'p_activity_id': activityId,
      });

  @override
  Future<void> updateRequestDraft(String requestId, RequestUrgency urgency, List<LineInput> lines, String? remarks) =>
      _rpc<void>('update_request_draft', {
        'p_request_id': requestId,
        'p_urgency': urgency.db,
        'p_lines': [for (final l in lines) l.toJson()],
        'p_remarks': remarks,
      });

  @override
  Future<void> submitRequest(String requestId) => _rpc<void>('submit_request', {'p_request_id': requestId});

  @override
  Future<void> approveRequest(String requestId, Map<String, String> rateMarks) =>
      _rpc<void>('approve_request', {'p_request_id': requestId, 'p_rate_marks': rateMarks});

  @override
  Future<void> rejectRequest(String requestId, String reason) =>
      _rpc<void>('reject_request', {'p_request_id': requestId, 'p_reason': reason});

  @override
  Future<void> assignPurchase(String requestId, String riderId, Map<String, String> lineVendors) => _rpc<void>(
      'assign_purchase', {'p_request_id': requestId, 'p_rider_id': riderId, 'p_line_vendors': lineVendors});

  @override
  Future<void> markPickedUp(String requestId) => _rpc<void>('mark_picked_up', {'p_request_id': requestId});

  @override
  Future<String?> recordDelivery(String requestId, Map<String, DeliveryInput> lines) => _rpc<String?>(
      'record_delivery', {'p_request_id': requestId, 'p_lines': {for (final e in lines.entries) e.key: e.value.toJson()}});

  @override
  Future<void> recordBill(String requestId, BillType billType, PaymentMode paymentMode) => _rpc<void>('record_bill',
      {'p_request_id': requestId, 'p_bill_type': billType.db, 'p_payment_mode': paymentMode.db});

  @override
  Future<void> verifyRequest(String requestId) => _rpc<void>('verify_request', {'p_request_id': requestId});

  @override
  Future<void> cancelRequest(String requestId) => _rpc<void>('cancel_request', {'p_request_id': requestId});

  @override
  Future<RequestFile> uploadRequestFile(
          String firmId, String requestId, Uint8List bytes, String name, String? mime, RequestFileKind kind) =>
      guarded(() async {
        final path = requestFilePath(firmId, requestId, _uuid.v4(), name);
        final bucket = _client.storage.from(projectFilesBucket);
        await bucket.uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
        try {
          final id = await _client.rpc('register_request_file', params: {
            'p_request_id': requestId,
            'p_path': path,
            'p_name': name,
            'p_mime': mime,
            'p_size_bytes': bytes.length,
            'p_kind': kind.db,
          }) as String;
          return RequestFile(id: id, kind: kind, path: path, name: name, mime: mime);
        } catch (_) {
          await bucket.remove([path]); // don't leave an unregistered object behind
          rethrow;
        }
      });

  @override
  Future<List<RecentOrder>> recentItemOrders(StockLocation location, List<String> itemIds) => itemIds.isEmpty
      ? Future.value(const [])
      : _rows('recent_item_orders', {'p_location': location.toJson(), 'p_item_ids': itemIds}, RecentOrder.fromJson);

  @override
  Future<List<MaterialRequestSummary>> listMaterialRequests(String firmId, String filter) =>
      _rows('list_material_requests', {'p_firm_id': firmId, 'p_filter': filter}, MaterialRequestSummary.fromJson);

  @override
  Future<MaterialRequest> getMaterialRequest(String requestId) => guarded(() async => MaterialRequest.fromJson(
      await _client.rpc('get_material_request', params: {'p_request_id': requestId}) as Map<String, dynamic>));

  @override
  Future<List<StockLevel>> stockLevels(StockLocation location) =>
      _rows('stock_levels', {'p_location': location.toJson()}, StockLevel.fromJson);

  @override
  Future<List<TimelineEntry>> itemTimeline(String itemId, StockLocation location) =>
      _rows('item_timeline', {'p_item_id': itemId, 'p_location': location.toJson()}, TimelineEntry.fromJson);

  @override
  Future<String> adjustStock(StockLocation location, String itemId, StockMoveKind kind, num qty, String reason) =>
      _rpc<String>('adjust_stock', {
        'p_location': location.toJson(),
        'p_item_id': itemId,
        'p_kind': kind.db,
        'p_qty': qty,
        'p_reason': reason,
      });

  @override
  Future<String> createTransfer(
          String firmId, StockLocation from, StockLocation to, List<TransferLineInput> lines, String? notes) =>
      _rpc<String>('create_transfer', {
        'p_firm_id': firmId,
        'p_from': from.toJson(),
        'p_to': to.toJson(),
        'p_lines': [for (final l in lines) {'item_id': l.itemId, 'qty': l.qty}],
        'p_notes': notes,
      });

  @override
  Future<void> pickupTransfer(String transferId, {String? riderId}) =>
      _rpc<void>('pickup_transfer', {'p_transfer_id': transferId, 'p_rider_id': riderId});

  @override
  Future<void> receiveTransfer(String transferId) => _rpc<void>('receive_transfer', {'p_transfer_id': transferId});

  @override
  Future<void> cancelTransfer(String transferId) => _rpc<void>('cancel_transfer', {'p_transfer_id': transferId});

  @override
  Future<void> setStockThreshold(StockLocation location, String itemId, num? minQty) => _rpc<void>(
      'set_stock_threshold', {'p_location': location.toJson(), 'p_item_id': itemId, 'p_min_qty': minQty});

  @override
  Future<void> setStockWatch(String itemId, bool watch) =>
      _rpc<void>('set_stock_watch', {'p_item_id': itemId, 'p_watch': watch});

  @override
  Future<List<LocatedStock>> myStockWatch(String firmId) =>
      _rows('my_stock_watch', {'p_firm_id': firmId}, LocatedStock.fromJson);

  @override
  Future<List<LocatedStock>> lowStock(String firmId) =>
      _rows('low_stock', {'p_firm_id': firmId}, (r) => LocatedStock.fromJson({...r, 'low': true}));

  @override
  Future<List<MostOrderedItem>> mostOrderedItems(String firmId) =>
      _rows('most_ordered_items', {'p_firm_id': firmId}, MostOrderedItem.fromJson);

  @override
  Future<List<TransferSummary>> listTransfers(String firmId) =>
      _rows('list_transfers', {'p_firm_id': firmId}, TransferSummary.fromJson);

  @override
  Future<Set<String>> watchedItemIds(String firmId) => guarded(() async {
        final rows = await _client.from('stock_watch').select('item_id').eq('firm_id', firmId);
        return {for (final r in rows) r['item_id'] as String};
      });

  @override
  Future<String> signedUrl(String path) =>
      guarded(() => _client.storage.from(projectFilesBucket).createSignedUrl(path, 3600));
}
