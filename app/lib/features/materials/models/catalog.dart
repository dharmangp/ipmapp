class CatalogItem {
  const CatalogItem({
    required this.id,
    this.code,
    required this.name,
    this.brand,
    this.size,
    this.colour,
    required this.unit,
    this.category,
    this.defaultRatePaise,
  });

  factory CatalogItem.fromJson(Map<String, dynamic> j) => CatalogItem(
        id: j['id'] as String,
        code: j['code'] as String?,
        name: j['name'] as String,
        brand: j['brand'] as String?,
        size: j['size'] as String?,
        colour: j['colour'] as String?,
        unit: j['unit'] as String,
        category: j['category'] as String?,
        defaultRatePaise: j['default_rate_paise'] as int?,
      );

  final String id;
  final String? code;
  final String name;
  final String? brand;
  final String? size;
  final String? colour;
  final String unit;
  final String? category;
  final int? defaultRatePaise;

  /// Brand, size and colour, for a second line under the name.
  String get details => [brand, size, colour].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

  /// True when any searchable field contains [query] (case-insensitive).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [name, code, brand, size, colour, unit, category]
        .whereType<String>()
        .any((f) => f.toLowerCase().contains(q));
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'brand': brand,
        'size': size,
        'colour': colour,
        'unit': unit,
        'category': category,
        'default_rate_paise': defaultRatePaise,
      };
}

class Vendor {
  const Vendor({required this.id, required this.name, this.phone, this.gstin});

  factory Vendor.fromJson(Map<String, dynamic> j) =>
      Vendor(id: j['id'] as String, name: j['name'] as String, phone: j['phone'] as String?, gstin: j['gstin'] as String?);

  final String id;
  final String name;
  final String? phone;
  final String? gstin;
}

class Store {
  const Store({
    required this.id,
    required this.name,
    this.address,
    this.lat,
    this.lng,
    this.geofenceM = 70,
    this.active = true,
  });

  factory Store.fromJson(Map<String, dynamic> j) => Store(
        id: j['id'] as String,
        name: j['name'] as String,
        address: j['address'] as String?,
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        geofenceM: j['geofence_m'] as int? ?? 70,
        active: j['active'] as bool? ?? true,
      );

  final String id;
  final String name;
  final String? address;
  final double? lat;
  final double? lng;
  final int geofenceM;
  final bool active;
}
