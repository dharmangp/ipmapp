DateTime? _dateOrNull(Object? v) => v == null ? null : DateTime.parse(v as String);
DateTime? _tsOrNull(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

enum ApprovalStatus {
  draft('draft'),
  pending('pending'),
  approved('approved'),
  changesRequested('changes_requested'),
  rejected('rejected');

  const ApprovalStatus(this.db);

  final String db;

  static ApprovalStatus fromDb(String v) => values.firstWhere((s) => s.db == v, orElse: () => draft);

  /// The author may edit options and send.
  bool get editable => this == draft || this == changesRequested || this == rejected;
}

enum ApprovalCategory {
  layout('layout'),
  render3d('render_3d'),
  laminate('laminate'),
  veneer('veneer'),
  tile('tile'),
  stone('stone'),
  paintShade('paint_shade'),
  hardware('hardware'),
  fabric('fabric'),
  lightFixture('light_fixture'),
  other('other');

  const ApprovalCategory(this.db);

  final String db;

  static ApprovalCategory fromDb(String v) => values.firstWhere((c) => c.db == v, orElse: () => other);
}

enum ApprovalResponseKind {
  approved('approved'),
  rejected('rejected'),
  changes('changes');

  const ApprovalResponseKind(this.db);

  final String db;

  static ApprovalResponseKind fromDb(String v) => values.firstWhere((r) => r.db == v, orElse: () => changes);
}

class ApprovalFile {
  const ApprovalFile({required this.path, required this.name, this.mime});

  final String path;
  final String name;
  final String? mime;

  bool get isPdf => (mime ?? '').contains('pdf') || name.toLowerCase().endsWith('.pdf');

  factory ApprovalFile.fromJson(Map<String, dynamic> j) =>
      ApprovalFile(path: j['path'] as String, name: j['name'] as String? ?? '', mime: j['mime'] as String?);
}

class ApprovalOption {
  const ApprovalOption({
    required this.id,
    required this.revision,
    required this.label,
    this.code,
    this.brand,
    this.priceDiffPaise,
    this.notes,
    this.position = 0,
    this.files = const [],
  });

  final String id;
  final int revision;
  final String label;
  final String? code;
  final String? brand;
  final int? priceDiffPaise;
  final String? notes;
  final int position;
  final List<ApprovalFile> files;

  factory ApprovalOption.fromJson(Map<String, dynamic> j) => ApprovalOption(
        id: j['id'] as String,
        revision: (j['revision'] as num).toInt(),
        label: j['label'] as String,
        code: j['code'] as String?,
        brand: j['brand'] as String?,
        priceDiffPaise: (j['price_diff_paise'] as num?)?.toInt(),
        notes: j['notes'] as String?,
        position: (j['position'] as num?)?.toInt() ?? 0,
        files: [for (final f in (j['files'] as List?) ?? const []) ApprovalFile.fromJson(f as Map<String, dynamic>)],
      );
}

/// A recorded client response.
class ApprovalResponse {
  const ApprovalResponse({required this.revision, required this.kind, required this.at, this.optionId, this.comment, this.byName});

  final int revision;
  final ApprovalResponseKind kind;
  final String? optionId;
  final String? comment;
  final String? byName;
  final DateTime at;

  factory ApprovalResponse.fromJson(Map<String, dynamic> j) => ApprovalResponse(
        revision: (j['revision'] as num).toInt(),
        kind: ApprovalResponseKind.fromDb(j['response'] as String),
        optionId: j['option_id'] as String?,
        comment: j['comment'] as String?,
        byName: j['by_name'] as String?,
        at: _tsOrNull(j['created_at']) ?? DateTime.now(),
      );
}

class ApprovalItem {
  const ApprovalItem({
    required this.id,
    required this.projectId,
    required this.title,
    required this.category,
    required this.status,
    required this.revision,
    this.room,
    this.dueDate,
    this.approvedOptionId,
    this.lockedAt,
    this.blocksActivities = false,
    this.activityIds = const [],
    this.options = const [],
    this.responses = const [],
    this.overdue = false,
    this.projectName,
  });

  final String id;
  final String projectId;
  final String title;
  final String? room;
  final ApprovalCategory category;
  final DateTime? dueDate;
  final ApprovalStatus status;
  final int revision;
  final String? approvedOptionId;
  final DateTime? lockedAt;
  final bool blocksActivities;
  final List<String> activityIds;
  final List<ApprovalOption> options;
  final List<ApprovalResponse> responses;
  final bool overdue;
  final String? projectName;

  bool get locked => status == ApprovalStatus.approved;

  List<ApprovalOption> optionsFor(int rev) => [for (final o in options) if (o.revision == rev) o]
    ..sort((a, b) => a.position.compareTo(b.position));

  List<ApprovalResponse> responsesFor(int rev) => [for (final r in responses) if (r.revision == rev) r];

  ApprovalOption? get approvedOption => options.where((o) => o.id == approvedOptionId).firstOrNull;

  factory ApprovalItem.fromJson(Map<String, dynamic> j) => ApprovalItem(
        id: j['id'] as String,
        projectId: j['project_id'] as String,
        title: j['title'] as String,
        room: j['room'] as String?,
        category: ApprovalCategory.fromDb(j['category'] as String),
        dueDate: _dateOrNull(j['due_date']),
        status: ApprovalStatus.fromDb(j['status'] as String),
        revision: (j['revision'] as num?)?.toInt() ?? 1,
        approvedOptionId: j['approved_option_id'] as String?,
        lockedAt: _tsOrNull(j['locked_at']),
        blocksActivities: j['blocks_activities'] as bool? ?? false,
        activityIds: [for (final a in (j['activity_ids'] as List?) ?? const []) a as String],
        options: [for (final o in (j['options'] as List?) ?? const []) ApprovalOption.fromJson(o as Map<String, dynamic>)],
        responses: [for (final r in (j['responses'] as List?) ?? const []) ApprovalResponse.fromJson(r as Map<String, dynamic>)],
        overdue: j['overdue'] as bool? ?? false,
        projectName: j['project_name'] as String?,
      );
}

class OverdueApproval {
  const OverdueApproval({
    required this.id,
    required this.projectId,
    required this.project,
    required this.title,
    required this.daysOverdue,
    this.dueDate,
  });

  final String id;
  final String projectId;
  final String project;
  final String title;
  final DateTime? dueDate;
  final int daysOverdue;

  factory OverdueApproval.fromJson(Map<String, dynamic> j) => OverdueApproval(
        id: j['id'] as String,
        projectId: j['project_id'] as String,
        project: j['project'] as String? ?? '',
        title: j['title'] as String,
        dueDate: _dateOrNull(j['due_date']),
        daysOverdue: (j['days_overdue'] as num?)?.toInt() ?? 0,
      );
}
