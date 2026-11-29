import 'stock.dart';

enum RequestStatus {
  draft('draft'),
  pendingApproval('pending_approval'),
  approved('approved'),
  waitingDelivery('waiting_delivery'),
  pickedUp('picked_up'),
  deliveredBillPending('delivered_bill_pending'),
  deliveredBillUploaded('delivered_bill_uploaded'),
  verified('verified'),
  rejected('rejected'),
  cancelled('cancelled');

  const RequestStatus(this.db);

  final String db;

  static RequestStatus fromDb(String v) => values.firstWhere((s) => s.db == v);

  /// The happy path, in order, for the status stepper.
  static const flow = [
    draft,
    pendingApproval,
    approved,
    waitingDelivery,
    pickedUp,
    deliveredBillPending,
    deliveredBillUploaded,
    verified,
  ];
}

enum RequestUrgency {
  jet('jet'),
  turbo('turbo'),
  normal('normal');

  const RequestUrgency(this.db);

  final String db;

  static RequestUrgency fromDb(String v) => values.firstWhere((u) => u.db == v);
}

enum RequestKind {
  standard('standard'),
  photo('photo');

  const RequestKind(this.db);

  final String db;

  static RequestKind fromDb(String v) => values.firstWhere((k) => k.db == v);
}

enum LineRateStatus {
  pending('pending'),
  approved('approved'),
  wrong('wrong');

  const LineRateStatus(this.db);

  final String db;

  static LineRateStatus fromDb(String v) => values.firstWhere((s) => s.db == v);
}

enum BillType {
  gst('gst'),
  nonGst('non_gst'),
  none('none');

  const BillType(this.db);

  final String db;

  static BillType fromDb(String v) => values.firstWhere((b) => b.db == v);
}

enum PaymentMode {
  advance('advance'),
  credit('credit');

  const PaymentMode(this.db);

  final String db;

  static PaymentMode fromDb(String v) => values.firstWhere((p) => p.db == v);
}

enum RequestFileKind {
  photo('photo'),
  deliveryPhoto('delivery_photo'),
  bill('bill');

  const RequestFileKind(this.db);

  final String db;

  static RequestFileKind fromDb(String v) => values.firstWhere((k) => k.db == v);
}

String requestNumber(int number) => 'MR-${number.toString().padLeft(4, '0')}';

DateTime _ts(Object? v) => DateTime.parse(v as String).toLocal();
DateTime? _tsOrNull(Object? v) => v == null ? null : _ts(v);

class MaterialRequestSummary {
  const MaterialRequestSummary({
    required this.id,
    required this.number,
    required this.status,
    required this.kind,
    required this.urgency,
    required this.location,
    required this.locationName,
    this.requestedByName,
    required this.lineCount,
    required this.totalPaise,
    required this.createdAt,
    required this.waitingDays,
  });

  factory MaterialRequestSummary.fromJson(Map<String, dynamic> j) => MaterialRequestSummary(
        id: j['id'] as String,
        number: j['number'] as int,
        status: RequestStatus.fromDb(j['status'] as String),
        kind: RequestKind.fromDb(j['kind'] as String),
        urgency: RequestUrgency.fromDb(j['urgency'] as String),
        location: StockLocation.fromRow(j),
        locationName: (j['project_name'] ?? j['store_name'] ?? '') as String,
        requestedByName: j['requested_by_name'] as String?,
        lineCount: j['line_count'] as int? ?? 0,
        totalPaise: (j['total_paise'] as num?)?.toInt(),
        createdAt: _ts(j['created_at']),
        waitingDays: j['waiting_days'] as int? ?? 0,
      );

  final String id;
  final int number;
  final RequestStatus status;
  final RequestKind kind;
  final RequestUrgency urgency;
  final StockLocation location;
  final String locationName;
  final String? requestedByName;
  final int lineCount;

  /// Null when the caller may not see rates.
  final int? totalPaise;
  final DateTime createdAt;
  final int waitingDays;

  String get displayNumber => requestNumber(number);
}

class RequestLine {
  const RequestLine({
    required this.id,
    required this.position,
    required this.itemId,
    required this.itemName,
    required this.unit,
    required this.qty,
    required this.ratePaise,
    required this.rateStatus,
    this.vendorId,
    this.vendorName,
    this.issuedTo,
    this.deliveredQty,
    this.unavailable = false,
    this.ffeItemId,
  });

  factory RequestLine.fromJson(Map<String, dynamic> j) => RequestLine(
        id: j['id'] as String,
        position: j['position'] as int,
        itemId: j['item_id'] as String,
        itemName: j['item_name'] as String,
        unit: j['unit'] as String,
        qty: j['qty'] as num,
        ratePaise: (j['rate_paise'] as num?)?.toInt(),
        rateStatus: LineRateStatus.fromDb(j['rate_status'] as String? ?? 'pending'),
        vendorId: j['vendor_id'] as String?,
        vendorName: j['vendor_name'] as String?,
        issuedTo: j['issued_to'] as String?,
        deliveredQty: j['delivered_qty'] as num?,
        unavailable: j['unavailable'] as bool? ?? false,
        ffeItemId: j['ffe_item_id'] as String?,
      );

  final String id;
  final int position;
  final String itemId;
  final String itemName;
  final String unit;
  final num qty;

  /// Null when the caller may not see rates.
  final int? ratePaise;
  final LineRateStatus rateStatus;
  final String? vendorId;
  final String? vendorName;
  final String? issuedTo;
  final num? deliveredQty;
  final bool unavailable;
  final String? ffeItemId;

  int? get totalPaise => ratePaise == null ? null : (qty * ratePaise!).round();

  /// Back to the shape `update_request_draft` takes, keeping links.
  /// A hidden rate goes back as 0; the server keeps the stored rate for callers who can't see it.
  LineInput toInput() =>
      LineInput(itemId: itemId, qty: qty, ratePaise: ratePaise ?? 0, issuedTo: issuedTo, ffeItemId: ffeItemId);
}

class RequestFile {
  const RequestFile({required this.id, required this.kind, required this.path, required this.name, this.mime});

  factory RequestFile.fromJson(Map<String, dynamic> j) => RequestFile(
        id: j['id'] as String,
        kind: RequestFileKind.fromDb(j['kind'] as String),
        path: j['path'] as String,
        name: j['name'] as String,
        mime: j['mime'] as String?,
      );

  final String id;
  final RequestFileKind kind;
  final String path;
  final String name;
  final String? mime;
}

/// What the caller may do with a request right now (computed by the server).
class RequestRights {
  const RequestRights({
    this.edit = false,
    this.submit = false,
    this.approve = false,
    this.buy = false,
    this.pickup = false,
    this.deliver = false,
    this.bill = false,
    this.verify = false,
    this.cancel = false,
  });

  factory RequestRights.fromJson(Map<String, dynamic>? j) {
    bool b(String k) => j?[k] as bool? ?? false;
    return RequestRights(
      edit: b('edit'),
      submit: b('submit'),
      approve: b('approve'),
      buy: b('buy'),
      pickup: b('pickup'),
      deliver: b('deliver'),
      bill: b('bill'),
      verify: b('verify'),
      cancel: b('cancel'),
    );
  }

  final bool edit;
  final bool submit;
  final bool approve;
  final bool buy;
  final bool pickup;
  final bool deliver;
  final bool bill;
  final bool verify;
  final bool cancel;
}

class MaterialRequest {
  const MaterialRequest({
    required this.id,
    required this.firmId,
    required this.number,
    required this.status,
    required this.kind,
    required this.urgency,
    required this.location,
    required this.locationName,
    this.activityId,
    this.remarks,
    this.requestedBy,
    this.requestedByName,
    this.riderId,
    this.riderName,
    this.parentRequestId,
    this.parentNumber,
    this.rejectionReason,
    this.billType,
    this.paymentMode,
    required this.createdAt,
    this.submittedAt,
    this.approvedAt,
    this.deliveredAt,
    this.verifiedAt,
    required this.lines,
    required this.files,
    required this.can,
    this.canViewRates = true,
  });

  factory MaterialRequest.fromJson(Map<String, dynamic> j) => MaterialRequest(
        id: j['id'] as String,
        firmId: j['firm_id'] as String,
        number: j['number'] as int,
        status: RequestStatus.fromDb(j['status'] as String),
        kind: RequestKind.fromDb(j['kind'] as String),
        urgency: RequestUrgency.fromDb(j['urgency'] as String),
        location: StockLocation.fromRow(j),
        locationName: (j['project_name'] ?? j['store_name'] ?? '') as String,
        activityId: j['activity_id'] as String?,
        remarks: j['remarks'] as String?,
        requestedBy: j['requested_by'] as String?,
        requestedByName: j['requested_by_name'] as String?,
        riderId: j['rider_id'] as String?,
        riderName: j['rider_name'] as String?,
        parentRequestId: j['parent_request_id'] as String?,
        parentNumber: j['parent_number'] as int?,
        rejectionReason: j['rejection_reason'] as String?,
        billType: j['bill_type'] == null ? null : BillType.fromDb(j['bill_type'] as String),
        paymentMode: j['payment_mode'] == null ? null : PaymentMode.fromDb(j['payment_mode'] as String),
        createdAt: _ts(j['created_at']),
        submittedAt: _tsOrNull(j['submitted_at']),
        approvedAt: _tsOrNull(j['approved_at']),
        deliveredAt: _tsOrNull(j['delivered_at']),
        verifiedAt: _tsOrNull(j['verified_at']),
        lines: [for (final l in (j['lines'] as List? ?? const [])) RequestLine.fromJson(l as Map<String, dynamic>)],
        files: [for (final f in (j['files'] as List? ?? const [])) RequestFile.fromJson(f as Map<String, dynamic>)],
        can: RequestRights.fromJson(j['can'] as Map<String, dynamic>?),
        canViewRates: j['can_view_rates'] as bool? ?? true,
      );

  final String id;
  final String firmId;
  final int number;
  final RequestStatus status;
  final RequestKind kind;
  final RequestUrgency urgency;
  final StockLocation location;
  final String locationName;
  final String? activityId;
  final String? remarks;
  final String? requestedBy;
  final String? requestedByName;
  final String? riderId;
  final String? riderName;
  final String? parentRequestId;
  final int? parentNumber;
  final String? rejectionReason;
  final BillType? billType;
  final PaymentMode? paymentMode;
  final DateTime createdAt;
  final DateTime? submittedAt;
  final DateTime? approvedAt;
  final DateTime? deliveredAt;
  final DateTime? verifiedAt;
  final List<RequestLine> lines;
  final List<RequestFile> files;
  final RequestRights can;

  /// False when the server hid the rates from this caller.
  final bool canViewRates;

  String get displayNumber => requestNumber(number);

  int? get totalPaise => !canViewRates || lines.any((l) => l.ratePaise == null)
      ? null
      : lines.fold<int>(0, (sum, l) => sum + l.totalPaise!);
}

/// A line as the create/update RPCs take it.
class LineInput {
  const LineInput({required this.itemId, required this.qty, required this.ratePaise, this.issuedTo, this.ffeItemId});

  final String itemId;
  final num qty;
  final int ratePaise;
  final String? issuedTo;
  final String? ffeItemId;

  Map<String, Object> toJson() => {
        'item_id': itemId,
        'qty': qty,
        'rate_paise': ratePaise,
        'issued_to': ?issuedTo,
        'ffe_item_id': ?ffeItemId,
      };
}

/// What arrived for one line, for `record_delivery`.
class DeliveryInput {
  const DeliveryInput({required this.deliveredQty, this.unavailable = false});

  final num deliveredQty;
  final bool unavailable;

  Map<String, Object> toJson() => {'delivered_qty': unavailable ? 0 : deliveredQty, 'unavailable': unavailable};
}

class RecentOrder {
  const RecentOrder({required this.itemId, required this.recentCount, this.lastRatePaise, this.lastVendor, this.lastOrderedAt});

  factory RecentOrder.fromJson(Map<String, dynamic> j) => RecentOrder(
        itemId: j['item_id'] as String,
        recentCount: j['recent_count'] as int? ?? 0,
        lastRatePaise: (j['last_rate_paise'] as num?)?.toInt(),
        lastVendor: j['last_vendor'] as String?,
        lastOrderedAt: _tsOrNull(j['last_ordered_at']),
      );

  final String itemId;
  final int recentCount;
  final int? lastRatePaise;
  final String? lastVendor;
  final DateTime? lastOrderedAt;
}
