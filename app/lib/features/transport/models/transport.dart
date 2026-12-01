DateTime? _tsOrNull(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();
DateTime _date(Object? v) => DateTime.parse(v as String);
double? _num(Object? v) => (v as num?)?.toDouble();
List<String> _strings(Object? v) => [for (final s in (v as List?) ?? const []) s as String];

enum TransportKind {
  transport('transport'),
  machine('machine'),
  tool('tool');

  const TransportKind(this.db);

  final String db;

  static TransportKind fromDb(String v) => values.firstWhere((k) => k.db == v);
}

enum TransportStatus {
  draft('draft'),
  pendingApproval('pending_approval'),
  approved('approved'),
  assigned('assigned'),
  inProgress('in_progress'),
  completed('completed'),
  rejected('rejected'),
  cancelled('cancelled');

  const TransportStatus(this.db);

  final String db;

  static TransportStatus fromDb(String v) => values.firstWhere((s) => s.db == v);

  /// The happy path, in order, for the status stepper.
  static const flow = [draft, pendingApproval, approved, assigned, inProgress, completed];

  /// The spec's "open": waiting for approval through picked up.
  bool get isOpen => this == pendingApproval || this == approved || this == assigned || this == inProgress;
}

/// A transport, machine or tool request, as `list_transport_requests` returns it.
class TransportRequest {
  const TransportRequest({
    required this.id,
    required this.firmId,
    required this.number,
    required this.projectId,
    required this.projectName,
    required this.kind,
    required this.status,
    required this.title,
    required this.neededOn,
    required this.requestedBy,
    required this.createdAt,
    this.activityId,
    this.activityName,
    this.details,
    this.fromLocation,
    this.toLocation,
    this.qty,
    this.days,
    this.requestedByName,
    this.submittedAt,
    this.approvedAt,
    this.rejectReason,
    this.vendorId,
    this.vendorName,
    this.riderId,
    this.riderName,
    this.amountPaise,
    this.pickupPhotos = const [],
    this.dropPhotos = const [],
    this.pickedUpAt,
    this.completedAt,
    this.mine = false,
  });

  final String id;
  final String firmId;
  final int number;
  final String projectId;
  final String projectName;
  final String? activityId;
  final String? activityName;
  final TransportKind kind;
  final TransportStatus status;
  final String title;
  final String? details;
  final String? fromLocation;
  final String? toLocation;
  final double? qty;
  final DateTime neededOn;
  final double? days;
  final String requestedBy;
  final String? requestedByName;
  final DateTime? submittedAt;
  final DateTime? approvedAt;
  final String? rejectReason;
  final String? vendorId;
  final String? vendorName;
  final String? riderId;
  final String? riderName;
  final int? amountPaise;
  final List<String> pickupPhotos;
  final List<String> dropPhotos;
  final DateTime? pickedUpAt;
  final DateTime? completedAt;
  final DateTime createdAt;

  /// The caller raised it.
  final bool mine;

  String get numberLabel => 'TM-${number.toString().padLeft(4, '0')}';

  factory TransportRequest.fromJson(Map<String, dynamic> j) => TransportRequest(
        id: j['id'] as String,
        firmId: j['firm_id'] as String,
        number: (j['number'] as num).toInt(),
        projectId: j['project_id'] as String,
        projectName: j['project_name'] as String? ?? '',
        activityId: j['activity_id'] as String?,
        activityName: j['activity_name'] as String?,
        kind: TransportKind.fromDb(j['kind'] as String),
        status: TransportStatus.fromDb(j['status'] as String),
        title: j['title'] as String,
        details: j['details'] as String?,
        fromLocation: j['from_location'] as String?,
        toLocation: j['to_location'] as String?,
        qty: _num(j['qty']),
        neededOn: _date(j['needed_on']),
        days: _num(j['days']),
        requestedBy: j['requested_by'] as String,
        requestedByName: j['requested_by_name'] as String?,
        submittedAt: _tsOrNull(j['submitted_at']),
        approvedAt: _tsOrNull(j['approved_at']),
        rejectReason: j['reject_reason'] as String?,
        vendorId: j['vendor_id'] as String?,
        vendorName: j['vendor_name'] as String?,
        riderId: j['rider_id'] as String?,
        riderName: j['rider_name'] as String?,
        amountPaise: (j['amount_paise'] as num?)?.toInt(),
        pickupPhotos: _strings(j['pickup_photos']),
        dropPhotos: _strings(j['drop_photos']),
        pickedUpAt: _tsOrNull(j['picked_up_at']),
        completedAt: _tsOrNull(j['completed_at']),
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        mine: j['mine'] as bool? ?? false,
      );
}
