import 'dart:typed_data';

import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/catalog.dart';
import 'package:ipmapp/features/materials/models/request.dart';
import 'package:ipmapp/features/materials/models/stock.dart';

const fakeCement = CatalogItem(id: 'cem', name: 'Cement OPC 53', unit: 'bag', brand: 'UltraTech', defaultRatePaise: 42000);
const fakeTmt = CatalogItem(id: 'tmt', name: 'TMT 12mm', unit: 'kg');

RequestLine fakeLine(String id, CatalogItem item, num qty, int? ratePaise,
        {LineRateStatus rateStatus = LineRateStatus.pending, num? deliveredQty}) =>
    RequestLine(
      id: id,
      position: int.tryParse(id.substring(1)) ?? 1,
      itemId: item.id,
      itemName: item.name,
      unit: item.unit,
      qty: qty,
      ratePaise: ratePaise,
      rateStatus: rateStatus,
      deliveredQty: deliveredQty,
    );

MaterialRequest fakeRequest({
  String id = 'r1',
  int number = 42,
  RequestStatus status = RequestStatus.pendingApproval,
  RequestKind kind = RequestKind.standard,
  List<RequestLine>? lines,
  RequestRights can = const RequestRights(),
  StockLocation location = const StockLocation.project('p1'),
  bool canViewRates = true,
}) =>
    MaterialRequest(
      id: id,
      firmId: 'f1',
      number: number,
      status: status,
      kind: kind,
      urgency: RequestUrgency.normal,
      location: location,
      locationName: 'Sharma Residence',
      requestedBy: 'u1',
      requestedByName: 'Ravi',
      createdAt: DateTime(2026, 12, 2, 10),
      lines: lines ?? [fakeLine('l1', fakeCement, 50, 42000), fakeLine('l2', fakeTmt, 200, 6800)],
      files: const [],
      can: can,
      canViewRates: canViewRates,
    );

MaterialRequestSummary fakeRequestSummary(String id, int number,
        {RequestStatus status = RequestStatus.pendingApproval,
        int waitingDays = 0,
        StockLocation location = const StockLocation.project('p1'),
        String locationName = 'Sharma Residence',
        int? totalPaise = 3460000}) =>
    MaterialRequestSummary(
      id: id,
      number: number,
      status: status,
      kind: RequestKind.standard,
      urgency: RequestUrgency.normal,
      location: location,
      locationName: locationName,
      requestedByName: 'Ravi',
      lineCount: 2,
      totalPaise: totalPaise,
      createdAt: DateTime(2026, 12, 2, 10),
      waitingDays: waitingDays,
    );

/// Records calls; return values and errors are set per test.
class FakeMaterialsRepository implements MaterialsRepository {
  final calls = <String, List<List<Object?>>>{};
  final throwOn = <String, Object>{};

  List<CatalogItem> catalog = const [fakeCement, fakeTmt];
  List<Vendor> vendors = const [Vendor(id: 'v1', name: 'Shree Traders')];
  List<Store> stores = const [Store(id: 's1', name: 'Main Store')];
  List<MaterialRequestSummary> requests = const [];
  Map<String, MaterialRequest> details = {};
  List<RecentOrder> recentOrders = const [];
  List<StockLevel> levels = const [];
  List<TimelineEntry> timeline = const [];
  List<TransferSummary> transfers = const [];
  List<LocatedStock> watch = const [];
  Set<String> watched = {};
  List<LocatedStock> low = const [];
  List<MostOrderedItem> mostOrdered = const [];
  String? deliveryBalanceId;
  String createdRequestId = 'new-r';

  Future<T> _call<T>(String name, List<Object?> args, T result) async {
    calls.putIfAbsent(name, () => []).add(args);
    final e = throwOn.remove(name);
    if (e != null) throw e;
    return result;
  }

  int count(String name) => calls[name]?.length ?? 0;
  List<Object?> last(String name) => calls[name]!.last;

  @override
  Future<List<CatalogItem>> listCatalog(String firmId) async => catalog;
  @override
  Future<String> upsertCatalogItem(String firmId, Map<String, dynamic> item) =>
      _call('upsertCatalogItem', [firmId, item], 'new-item');
  @override
  Future<int> importCatalogItems(String firmId, List<Map<String, dynamic>> rows) =>
      _call('importCatalogItems', [firmId, rows], rows.length);
  @override
  Future<void> mergeCatalogItems(String keepId, List<String> mergeIds) =>
      _call('mergeCatalogItems', [keepId, mergeIds], null);
  @override
  Future<List<Vendor>> listVendors(String firmId) async => vendors;
  @override
  Future<String> upsertVendor(String firmId, Map<String, dynamic> vendor) =>
      _call('upsertVendor', [firmId, vendor], 'new-vendor');
  @override
  Future<List<Store>> listStores(String firmId) async => stores;
  @override
  Future<String> upsertStore(String firmId, Map<String, dynamic> store) =>
      _call('upsertStore', [firmId, store], 'new-store');

  @override
  Future<String> createMaterialRequest(String firmId, StockLocation location, RequestKind kind, RequestUrgency urgency,
          List<LineInput> lines, String? remarks,
          {String? activityId}) =>
      _call('createMaterialRequest',
          [firmId, location.toJson(), kind, urgency, [for (final l in lines) l.toJson()], remarks, activityId],
          createdRequestId);
  @override
  Future<void> updateRequestDraft(String requestId, RequestUrgency urgency, List<LineInput> lines, String? remarks) =>
      _call('updateRequestDraft', [requestId, urgency, [for (final l in lines) l.toJson()], remarks], null);
  @override
  Future<void> submitRequest(String requestId) => _call('submitRequest', [requestId], null);
  @override
  Future<void> approveRequest(String requestId, Map<String, String> rateMarks) =>
      _call('approveRequest', [requestId, rateMarks], null);
  @override
  Future<void> rejectRequest(String requestId, String reason) => _call('rejectRequest', [requestId, reason], null);
  @override
  Future<void> assignPurchase(String requestId, String riderId, Map<String, String> lineVendors) =>
      _call('assignPurchase', [requestId, riderId, lineVendors], null);
  @override
  Future<void> markPickedUp(String requestId) => _call('markPickedUp', [requestId], null);
  @override
  Future<String?> recordDelivery(String requestId, Map<String, DeliveryInput> lines) => _call('recordDelivery',
      [requestId, {for (final e in lines.entries) e.key: e.value.toJson()}], deliveryBalanceId);
  @override
  Future<void> recordBill(String requestId, BillType billType, PaymentMode paymentMode) =>
      _call('recordBill', [requestId, billType, paymentMode], null);
  @override
  Future<void> verifyRequest(String requestId) => _call('verifyRequest', [requestId], null);
  @override
  Future<void> cancelRequest(String requestId) => _call('cancelRequest', [requestId], null);
  @override
  Future<RequestFile> uploadRequestFile(
          String firmId, String requestId, Uint8List bytes, String name, String? mime, RequestFileKind kind) =>
      _call('uploadRequestFile', [firmId, requestId, name, kind],
          RequestFile(id: 'file-$name', kind: kind, path: '$firmId/materials/$requestId/$name', name: name));
  @override
  Future<List<RecentOrder>> recentItemOrders(StockLocation location, List<String> itemIds) =>
      _call('recentItemOrders', [location, itemIds], [for (final r in recentOrders) if (itemIds.contains(r.itemId)) r]);
  @override
  Future<List<MaterialRequestSummary>> listMaterialRequests(String firmId, String filter) =>
      _call('listMaterialRequests', [firmId, filter], requests);
  @override
  Future<MaterialRequest> getMaterialRequest(String requestId) async =>
      details[requestId] ?? fakeRequest(id: requestId);

  @override
  Future<List<StockLevel>> stockLevels(StockLocation location) => _call('stockLevels', [location], levels);
  @override
  Future<List<TimelineEntry>> itemTimeline(String itemId, StockLocation location) =>
      _call('itemTimeline', [itemId, location], timeline);
  @override
  Future<String> adjustStock(StockLocation location, String itemId, StockMoveKind kind, num qty, String reason) =>
      _call('adjustStock', [location, itemId, kind, qty, reason], 'mv1');
  @override
  Future<String> createTransfer(
          String firmId, StockLocation from, StockLocation to, List<TransferLineInput> lines, String? notes) =>
      _call('createTransfer', [firmId, from, to, [for (final l in lines) (l.itemId, l.qty)], notes], 'tr1');
  @override
  Future<void> pickupTransfer(String transferId, {String? riderId}) => _call('pickupTransfer', [transferId, riderId], null);
  @override
  Future<void> receiveTransfer(String transferId) => _call('receiveTransfer', [transferId], null);
  @override
  Future<void> cancelTransfer(String transferId) => _call('cancelTransfer', [transferId], null);
  @override
  Future<void> setStockThreshold(StockLocation location, String itemId, num? minQty) =>
      _call('setStockThreshold', [location, itemId, minQty], null);
  @override
  Future<void> setStockWatch(String itemId, bool watch) => _call('setStockWatch', [itemId, watch], null);
  @override
  Future<List<LocatedStock>> myStockWatch(String firmId) async => watch;
  @override
  Future<List<LocatedStock>> lowStock(String firmId) async => low;
  @override
  Future<List<MostOrderedItem>> mostOrderedItems(String firmId) async => mostOrdered;
  @override
  Future<List<TransferSummary>> listTransfers(String firmId) async => transfers;
  @override
  Future<Set<String>> watchedItemIds(String firmId) async => watched;
  @override
  Future<String> signedUrl(String path) async => 'https://example.test/$path';
}
