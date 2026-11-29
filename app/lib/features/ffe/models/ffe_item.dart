enum FfeCategory {
  furniture('furniture'),
  fixture('fixture'),
  finish('finish'),
  appliance('appliance'),
  softFurnishing('soft_furnishing'),
  lighting('lighting'),
  sanitaryware('sanitaryware');

  const FfeCategory(this.db);

  final String db;

  static FfeCategory fromDb(String v) => values.firstWhere((c) => c.db == v, orElse: () => furniture);
}

enum FfeSupplyMode {
  inHouse('in_house'),
  bought('bought'),
  clientSupplied('client_supplied');

  const FfeSupplyMode(this.db);

  final String db;

  static FfeSupplyMode fromDb(String v) => values.firstWhere((m) => m.db == v, orElse: () => bought);
}

enum FfeStatus {
  specified('specified'),
  awaitingApproval('awaiting_approval'),
  approved('approved'),
  ordered('ordered'),
  delivered('delivered'),
  installed('installed');

  const FfeStatus(this.db);

  final String db;

  static FfeStatus fromDb(String v) => values.firstWhere((s) => s.db == v);
}

class FfeItem {
  const FfeItem({
    required this.id,
    required this.projectId,
    required this.room,
    required this.name,
    required this.category,
    this.size,
    this.material,
    this.finish,
    this.colourCode,
    this.brand,
    this.model,
    required this.qty,
    required this.unit,
    this.imagePath,
    required this.supplyMode,
    this.vendorId,
    this.vendorName,
    this.budgetRatePaise,
    this.actualRatePaise,
    required this.status,
    this.notes,
    this.position = 0,
    this.activityIds = const [],
    this.requestId,
    this.requestNumber,
    this.canViewRates = true,
  });

  factory FfeItem.fromJson(Map<String, dynamic> j) => FfeItem(
        id: j['id'] as String,
        projectId: j['project_id'] as String,
        room: j['room'] as String,
        name: j['name'] as String,
        category: FfeCategory.fromDb(j['category'] as String),
        size: j['size'] as String?,
        material: j['material'] as String?,
        finish: j['finish'] as String?,
        colourCode: j['colour_code'] as String?,
        brand: j['brand'] as String?,
        model: j['model'] as String?,
        qty: j['qty'] as num? ?? 1,
        unit: j['unit'] as String? ?? 'nos',
        imagePath: j['image_path'] as String?,
        supplyMode: FfeSupplyMode.fromDb(j['supply_mode'] as String),
        vendorId: j['vendor_id'] as String?,
        vendorName: j['vendor_name'] as String?,
        budgetRatePaise: (j['budget_rate_paise'] as num?)?.toInt(),
        actualRatePaise: (j['actual_rate_paise'] as num?)?.toInt(),
        status: FfeStatus.fromDb(j['status'] as String),
        notes: j['notes'] as String?,
        position: j['position'] as int? ?? 0,
        activityIds: [for (final a in (j['activity_ids'] as List? ?? const [])) a as String],
        requestId: j['request_id'] as String?,
        requestNumber: j['request_number'] as int?,
        canViewRates: j['can_view_rates'] as bool? ?? true,
      );

  final String id;
  final String projectId;
  final String room;
  final String name;
  final FfeCategory category;
  final String? size;
  final String? material;
  final String? finish;
  final String? colourCode;
  final String? brand;
  final String? model;
  final num qty;
  final String unit;
  final String? imagePath;
  final FfeSupplyMode supplyMode;
  final String? vendorId;
  final String? vendorName;
  final int? budgetRatePaise;
  final int? actualRatePaise;
  final FfeStatus status;
  final String? notes;
  final int position;
  final List<String> activityIds;
  final String? requestId;
  final int? requestNumber;

  /// False when the server hid budget and actual rates from this caller.
  final bool canViewRates;

  int get budgetTotalPaise => ((budgetRatePaise ?? 0) * qty).round();
  int get actualTotalPaise => ((actualRatePaise ?? 0) * qty).round();

  /// Size, material, finish, colour and brand + model, for one line under the name.
  String get specLine {
    final brandModel = [brand, model].whereType<String>().where((s) => s.isNotEmpty).join(' ');
    return [size, material, finish, colourCode, brandModel].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
  }

  /// Only approved bought lines can be ordered in one step.
  bool get orderable => supplyMode == FfeSupplyMode.bought && status == FfeStatus.approved;

  Map<String, dynamic> toJson() => {
        'id': id,
        'room': room,
        'name': name,
        'category': category.db,
        'size': size,
        'material': material,
        'finish': finish,
        'colour_code': colourCode,
        'brand': brand,
        'model': model,
        'qty': qty,
        'unit': unit,
        'image_path': imagePath,
        'supply_mode': supplyMode.db,
        'vendor_id': vendorId,
        'budget_rate_paise': budgetRatePaise,
        'actual_rate_paise': actualRatePaise,
        'notes': notes,
        'activity_ids': activityIds,
      };
}

class FfeSummaryRow {
  const FfeSummaryRow(
      {required this.room, required this.category, required this.items, required this.budgetPaise, required this.actualPaise});

  factory FfeSummaryRow.fromJson(Map<String, dynamic> j) => FfeSummaryRow(
        room: j['room'] as String,
        category: FfeCategory.fromDb(j['category'] as String),
        items: j['items'] as int,
        budgetPaise: (j['budget_paise'] as num?)?.toInt(),
        actualPaise: (j['actual_paise'] as num?)?.toInt(),
      );

  final String room;
  final FfeCategory category;
  final int items;

  /// Null when the caller may not see rates.
  final int? budgetPaise;
  final int? actualPaise;
}
