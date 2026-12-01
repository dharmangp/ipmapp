import 'activity.dart';

enum SnagStatus {
  open('open'),
  closed('closed');

  const SnagStatus(this.db);

  final String db;

  static SnagStatus fromDb(String v) => values.firstWhere((s) => s.db == v);
}

enum IssueStatus {
  open('open'),
  inProgress('in_progress'),
  closed('closed');

  const IssueStatus(this.db);

  final String db;

  static IssueStatus fromDb(String v) => values.firstWhere((s) => s.db == v);
}

enum VariationStatus {
  draft('draft'),
  approved('approved'),
  rejected('rejected');

  const VariationStatus(this.db);

  final String db;

  static VariationStatus fromDb(String v) => values.firstWhere((s) => s.db == v);
}

enum FileKind {
  photo('photo'),
  document('document');

  const FileKind(this.db);

  final String db;

  static FileKind fromDb(String v) => values.firstWhere((k) => k.db == v);
}

DateTime _ts(Object v) => DateTime.parse(v as String).toLocal();

class Snag {
  const Snag({
    required this.id,
    required this.activityId,
    required this.title,
    this.room,
    this.ownerId,
    this.dueDate,
    required this.status,
    required this.createdAt,
  });

  factory Snag.fromJson(Map<String, dynamic> j) => Snag(
        id: j['id'] as String,
        activityId: j['activity_id'] as String,
        title: j['title'] as String,
        room: j['room'] as String?,
        ownerId: j['owner_id'] as String?,
        dueDate: parseDateOrNull(j['due_date']),
        status: SnagStatus.fromDb(j['status'] as String),
        createdAt: _ts(j['created_at']!),
      );

  final String id;
  final String activityId;
  final String title;
  final String? room;
  final String? ownerId;
  final DateTime? dueDate;
  final SnagStatus status;
  final DateTime createdAt;

  bool isOverdue(DateTime today) => status == SnagStatus.open && dueDate != null && dueDate!.isBefore(dateOnly(today));
}

class Issue {
  const Issue({
    required this.id,
    this.activityId,
    required this.title,
    this.description,
    this.ownerId,
    required this.status,
    this.createdBy,
    required this.createdAt,
  });

  factory Issue.fromJson(Map<String, dynamic> j) => Issue(
        id: j['id'] as String,
        activityId: j['activity_id'] as String?,
        title: j['title'] as String,
        description: j['description'] as String?,
        ownerId: j['owner_id'] as String?,
        status: IssueStatus.fromDb(j['status'] as String),
        createdBy: j['created_by'] as String?,
        createdAt: _ts(j['created_at']!),
      );

  final String id;
  final String? activityId;
  final String title;
  final String? description;
  final String? ownerId;
  final IssueStatus status;
  final String? createdBy;
  final DateTime createdAt;
}

class Variation {
  const Variation({
    required this.id,
    this.activityId,
    required this.title,
    this.description,
    required this.amountPaise,
    required this.status,
    required this.createdAt,
  });

  factory Variation.fromJson(Map<String, dynamic> j) => Variation(
        id: j['id'] as String,
        activityId: j['activity_id'] as String?,
        title: j['title'] as String,
        description: j['description'] as String?,
        amountPaise: (j['amount_paise'] as num).toInt(),
        status: VariationStatus.fromDb(j['status'] as String),
        createdAt: _ts(j['created_at']!),
      );

  final String id;
  final String? activityId;
  final String title;
  final String? description;
  final int amountPaise;
  final VariationStatus status;
  final DateTime createdAt;
}

class ProjectFile {
  const ProjectFile({
    required this.id,
    required this.kind,
    required this.path,
    required this.name,
    this.mime,
    required this.sizeBytes,
    this.caption,
    this.activityId,
    this.updateId,
    this.snagId,
    this.issueId,
    this.uploadedBy,
    required this.createdAt,
  });

  factory ProjectFile.fromJson(Map<String, dynamic> j) => ProjectFile(
        id: j['id'] as String,
        kind: FileKind.fromDb(j['kind'] as String),
        path: j['path'] as String,
        name: j['name'] as String,
        mime: j['mime'] as String?,
        sizeBytes: (j['size_bytes'] as num).toInt(),
        caption: j['caption'] as String?,
        activityId: j['activity_id'] as String?,
        updateId: j['update_id'] as String?,
        snagId: j['snag_id'] as String?,
        issueId: j['issue_id'] as String?,
        uploadedBy: j['uploaded_by'] as String?,
        createdAt: _ts(j['created_at']!),
      );

  final String id;
  final FileKind kind;
  final String path;
  final String name;
  final String? mime;
  final int sizeBytes;
  final String? caption;
  final String? activityId;
  final String? updateId;
  final String? snagId;
  final String? issueId;
  final String? uploadedBy;
  final DateTime createdAt;
}

class ProjectComment {
  const ProjectComment({required this.id, this.authorId, required this.body, required this.createdAt, this.clientVisible = false});

  factory ProjectComment.fromJson(Map<String, dynamic> j) => ProjectComment(
        id: j['id'] as String,
        authorId: j['author_id'] as String?,
        body: j['body'] as String,
        createdAt: _ts(j['created_at']!),
        clientVisible: j['client_visible'] as bool? ?? false,
      );

  final String id;
  final String? authorId;
  final String body;
  final DateTime createdAt;

  /// Shown in the client portal (the client's own comments, or firm comments marked for the client).
  final bool clientVisible;
}

class ActivityUpdate {
  const ActivityUpdate({
    required this.id,
    required this.activityId,
    this.authorId,
    required this.status,
    required this.progressPct,
    this.note,
    required this.createdAt,
  });

  factory ActivityUpdate.fromJson(Map<String, dynamic> j) => ActivityUpdate(
        id: j['id'] as String,
        activityId: j['activity_id'] as String,
        authorId: j['author_id'] as String?,
        status: ActivityStatus.fromDb(j['status'] as String),
        progressPct: j['progress_pct'] as int,
        note: j['note'] as String?,
        createdAt: _ts(j['created_at']!),
      );

  final String id;
  final String activityId;
  final String? authorId;
  final ActivityStatus status;
  final int progressPct;
  final String? note;
  final DateTime createdAt;
}

class ProjectTemplate {
  const ProjectTemplate({required this.id, required this.name, required this.isDefault});

  factory ProjectTemplate.fromJson(Map<String, dynamic> j) =>
      ProjectTemplate(id: j['id'] as String, name: j['name'] as String, isDefault: j['is_default'] as bool);

  final String id;
  final String name;
  final bool isDefault;
}
