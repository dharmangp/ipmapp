/// Where stock sits: a project site or a firm store, never both.
class StockLocation {
  const StockLocation.project(String this.projectId) : storeId = null;
  const StockLocation.store(String this.storeId) : projectId = null;

  /// From a row with `project_id` / `store_id` columns (either may carry a prefix such as `from_`).
  static StockLocation fromRow(Map<String, dynamic> j, [String prefix = '']) {
    final p = j['${prefix}project_id'] as String?;
    return p != null ? StockLocation.project(p) : StockLocation.store(j['${prefix}store_id'] as String);
  }

  final String? projectId;
  final String? storeId;

  bool get isProject => projectId != null;

  Map<String, String> toJson() => projectId != null ? {'project_id': projectId!} : {'store_id': storeId!};

  /// A stable key, for example for provider families and dropdown values.
  String get key => projectId != null ? 'p:$projectId' : 's:$storeId';

  static StockLocation fromKey(String key) =>
      key.startsWith('p:') ? StockLocation.project(key.substring(2)) : StockLocation.store(key.substring(2));

  @override
  bool operator ==(Object other) => other is StockLocation && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'StockLocation($key)';
}

enum StockMoveKind {
  delivery('delivery'),
  transferOut('transfer_out'),
  transferIn('transfer_in'),
  adjustment('adjustment'),
  disposal('disposal'),
  returnIn('return_in'),
  consumption('consumption');

  const StockMoveKind(this.db);

  final String db;

  /// Unknown kinds (added on the server later) read as an adjustment rather than breaking the timeline.
  static StockMoveKind fromDb(String v) => values.firstWhere((k) => k.db == v, orElse: () => adjustment);
}

enum TransferStatus {
  requested('requested'),
  pickedUp('picked_up'),
  received('received'),
  cancelled('cancelled');

  const TransferStatus(this.db);

  final String db;

  static TransferStatus fromDb(String v) => values.firstWhere((s) => s.db == v);
}

num _num(Object? v) => v as num;
num? _numOrNull(Object? v) => v as num?;

class StockLevel {
  const StockLevel({required this.itemId, required this.name, required this.unit, required this.qty, this.minQty, required this.low});

  factory StockLevel.fromJson(Map<String, dynamic> j) => StockLevel(
        itemId: j['item_id'] as String,
        name: j['name'] as String,
        unit: j['unit'] as String,
        qty: _num(j['qty']),
        minQty: _numOrNull(j['min_qty']),
        low: j['low'] as bool? ?? false,
      );

  final String itemId;
  final String name;
  final String unit;
  final num qty;
  final num? minQty;
  final bool low;
}

class TimelineEntry {
  const TimelineEntry(
      {required this.at, required this.kind, required this.qty, required this.balance, this.reason, this.ref, this.byName});

  factory TimelineEntry.fromJson(Map<String, dynamic> j) => TimelineEntry(
        at: DateTime.parse(j['at'] as String).toLocal(),
        kind: StockMoveKind.fromDb(j['kind'] as String),
        qty: _num(j['qty']),
        balance: _num(j['balance']),
        reason: j['reason'] as String?,
        ref: j['ref'] as String?,
        byName: j['by_name'] as String?,
      );

  final DateTime at;
  final StockMoveKind kind;
  final num qty;
  final num balance;
  final String? reason;
  final String? ref;
  final String? byName;
}

class TransferSummary {
  const TransferSummary({
    required this.id,
    required this.number,
    required this.status,
    required this.fromName,
    required this.toName,
    required this.from,
    required this.to,
    this.riderId,
    this.createdBy,
    required this.lineCount,
    required this.createdAt,
  });

  factory TransferSummary.fromJson(Map<String, dynamic> j) => TransferSummary(
        id: j['id'] as String,
        number: j['number'] as int,
        status: TransferStatus.fromDb(j['status'] as String),
        fromName: j['from_name'] as String? ?? '',
        toName: j['to_name'] as String? ?? '',
        from: StockLocation.fromRow(j, 'from_'),
        to: StockLocation.fromRow(j, 'to_'),
        riderId: j['rider_id'] as String?,
        createdBy: j['created_by'] as String?,
        lineCount: j['line_count'] as int? ?? 0,
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      );

  final String id;
  final int number;
  final TransferStatus status;
  final String fromName;
  final String toName;
  final StockLocation from;
  final StockLocation to;
  final String? riderId;
  final String? createdBy;
  final int lineCount;
  final DateTime createdAt;

  String get displayNumber => 'TR-${number.toString().padLeft(4, '0')}';
}

/// One item at one location, for the watchlist and the low-stock list.
class LocatedStock {
  const LocatedStock({
    required this.itemId,
    required this.name,
    required this.unit,
    required this.locationName,
    required this.location,
    required this.qty,
    this.minQty,
    required this.low,
  });

  factory LocatedStock.fromJson(Map<String, dynamic> j) => LocatedStock(
        itemId: j['item_id'] as String,
        name: j['name'] as String,
        unit: j['unit'] as String,
        locationName: j['location_name'] as String? ?? '',
        location: StockLocation.fromRow(j),
        qty: _num(j['qty']),
        minQty: _numOrNull(j['min_qty']),
        low: j['low'] as bool? ?? (j['min_qty'] != null),
      );

  final String itemId;
  final String name;
  final String unit;
  final String locationName;
  final StockLocation location;
  final num qty;
  final num? minQty;
  final bool low;
}

class MostOrderedItem {
  const MostOrderedItem({required this.itemId, required this.name, required this.unit, required this.orderCount});

  factory MostOrderedItem.fromJson(Map<String, dynamic> j) => MostOrderedItem(
        itemId: j['item_id'] as String,
        name: j['name'] as String,
        unit: j['unit'] as String,
        orderCount: j['order_count'] as int,
      );

  final String itemId;
  final String name;
  final String unit;
  final int orderCount;
}

/// One item and quantity on a transfer.
typedef TransferLineInput = ({String itemId, num qty});
