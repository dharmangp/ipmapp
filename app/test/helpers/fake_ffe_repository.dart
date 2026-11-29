import 'dart:typed_data';

import 'package:ipmapp/features/ffe/data/ffe_repository.dart';
import 'package:ipmapp/features/ffe/models/ffe_item.dart';
import 'package:ipmapp/features/materials/models/request.dart';

FfeItem fakeFfe(String id, String name,
        {String room = 'Living',
        FfeCategory category = FfeCategory.furniture,
        FfeSupplyMode supplyMode = FfeSupplyMode.bought,
        FfeStatus status = FfeStatus.specified,
        int? budgetRatePaise,
        num qty = 1,
        bool canViewRates = true}) =>
    FfeItem(
      id: id,
      projectId: 'p1',
      room: room,
      name: name,
      category: category,
      qty: qty,
      unit: 'nos',
      supplyMode: supplyMode,
      budgetRatePaise: budgetRatePaise,
      status: status,
      canViewRates: canViewRates,
    );

/// Records calls; return values and errors are set per test.
class FakeFfeRepository implements FfeRepository {
  final calls = <String, List<List<Object?>>>{};
  final throwOn = <String, Object>{};
  List<FfeItem> items = [];
  List<FfeSummaryRow> summary = [];
  bool canEdit = true;
  String orderedRequestId = 'r3';

  Future<T> _call<T>(String name, List<Object?> args, T result) async {
    calls.putIfAbsent(name, () => []).add(args);
    final e = throwOn.remove(name);
    if (e != null) throw e;
    return result;
  }

  int count(String name) => calls[name]?.length ?? 0;

  @override
  Future<List<FfeItem>> listFfe(String projectId) async => items;
  @override
  Future<bool> canEditFfe(String projectId) async => canEdit;
  @override
  Future<String> upsertFfeItem(String projectId, Map<String, dynamic> item) =>
      _call('upsertFfeItem', [projectId, item], 'new-ffe');
  @override
  Future<void> deleteFfeItem(String itemId) => _call('deleteFfeItem', [itemId], null);
  @override
  Future<void> setFfeStatus(String itemId, FfeStatus status) => _call('setFfeStatus', [itemId, status], null);
  @override
  Future<int> importFfeItems(String projectId, List<Map<String, dynamic>> rows) =>
      _call('importFfeItems', [projectId, rows], rows.length);
  @override
  Future<String> orderFfeItems(List<String> itemIds, {RequestUrgency urgency = RequestUrgency.normal}) =>
      _call('orderFfeItems', [itemIds], orderedRequestId);
  @override
  Future<List<FfeSummaryRow>> ffeSummary(String projectId) async => summary;
  @override
  Future<String> uploadFfeImage(String firmId, String projectId, Uint8List bytes, String name, String? mime) =>
      _call('uploadFfeImage', [firmId, projectId, name], '$firmId/projects/$projectId/$name');
}
