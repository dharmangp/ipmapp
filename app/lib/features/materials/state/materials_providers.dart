import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/materials_repository.dart';
import '../models/catalog.dart';
import '../models/request.dart';
import '../models/stock.dart';

MaterialsRepository _repo(Ref ref) => ref.watch(materialsRepositoryProvider);

final catalogProvider = FutureProvider.family<List<CatalogItem>, String>((ref, firmId) => _repo(ref).listCatalog(firmId));

final vendorsProvider = FutureProvider.family<List<Vendor>, String>((ref, firmId) => _repo(ref).listVendors(firmId));

final storesProvider = FutureProvider.family<List<Store>, String>((ref, firmId) => _repo(ref).listStores(firmId));

/// Requests for (firm, filter).
final requestsProvider = FutureProvider.family<List<MaterialRequestSummary>, (String, String)>(
    (ref, key) => _repo(ref).listMaterialRequests(key.$1, key.$2));

final requestDetailProvider =
    FutureProvider.family<MaterialRequest, String>((ref, requestId) => _repo(ref).getMaterialRequest(requestId));

final stockLevelsProvider =
    FutureProvider.family<List<StockLevel>, StockLocation>((ref, location) => _repo(ref).stockLevels(location));

/// Timeline for (item, location).
final itemTimelineProvider = FutureProvider.family<List<TimelineEntry>, (String, StockLocation)>(
    (ref, key) => _repo(ref).itemTimeline(key.$1, key.$2));

final transfersProvider =
    FutureProvider.family<List<TransferSummary>, String>((ref, firmId) => _repo(ref).listTransfers(firmId));

final myStockWatchProvider =
    FutureProvider.family<List<LocatedStock>, String>((ref, firmId) => _repo(ref).myStockWatch(firmId));

final watchedItemIdsProvider =
    FutureProvider.family<Set<String>, String>((ref, firmId) => _repo(ref).watchedItemIds(firmId));

final lowStockProvider = FutureProvider.family<List<LocatedStock>, String>((ref, firmId) => _repo(ref).lowStock(firmId));

final mostOrderedProvider =
    FutureProvider.family<List<MostOrderedItem>, String>((ref, firmId) => _repo(ref).mostOrderedItems(firmId));

/// Refreshes request lists and one request after a change.
void refreshRequests(WidgetRef ref, [String? requestId]) {
  ref.invalidate(requestsProvider);
  if (requestId != null) ref.invalidate(requestDetailProvider(requestId));
}

/// Refreshes stock views after a delivery, adjustment or transfer.
void refreshStock(WidgetRef ref) {
  ref.invalidate(stockLevelsProvider);
  ref.invalidate(itemTimelineProvider);
  ref.invalidate(transfersProvider);
  ref.invalidate(myStockWatchProvider);
  ref.invalidate(watchedItemIdsProvider);
  ref.invalidate(lowStockProvider);
}
