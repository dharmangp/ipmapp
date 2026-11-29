/// Dates in the plan are calendar dates (no time). Parsed as local midnight.
DateTime parseDate(String s) {
  final d = DateTime.parse(s);
  return DateTime(d.year, d.month, d.day);
}

DateTime? parseDateOrNull(Object? s) => s == null ? null : parseDate(s as String);

/// `yyyy-mm-dd` for the database.
String dbDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

enum ActivityStatus {
  notStarted('not_started'),
  inProgress('in_progress'),
  onHold('on_hold'),
  done('done'),
  skipped('skipped');

  const ActivityStatus(this.db);

  final String db;

  static ActivityStatus fromDb(String v) => values.firstWhere((s) => s.db == v);
}

enum ActivityKind {
  standard('standard'),
  snagWalkthrough('snag_walkthrough'),
  snagRectification('snag_rectification'),
  handover('handover');

  const ActivityKind(this.db);

  final String db;

  static ActivityKind fromDb(String v) => values.firstWhere((k) => k.db == v);
}

class Activity {
  const Activity({
    required this.id,
    required this.phaseId,
    required this.parentId,
    required this.code,
    required this.name,
    required this.position,
    required this.kind,
    required this.optional,
    required this.status,
    required this.progressPct,
    required this.ownerId,
    required this.plannedStart,
    required this.plannedEnd,
    required this.actualStart,
    required this.actualEnd,
    required this.rooms,
    required this.notes,
    required this.dependsOn,
  });

  factory Activity.fromJson(Map<String, dynamic> j) => Activity(
        id: j['id'] as String,
        phaseId: j['phase_id'] as String,
        parentId: j['parent_id'] as String?,
        code: j['code'] as String,
        name: j['name'] as String,
        position: j['position'] as int,
        kind: ActivityKind.fromDb(j['kind'] as String),
        optional: j['optional'] as bool,
        status: ActivityStatus.fromDb(j['status'] as String),
        progressPct: j['progress_pct'] as int,
        ownerId: j['owner_id'] as String?,
        plannedStart: parseDate(j['planned_start'] as String),
        plannedEnd: parseDate(j['planned_end'] as String),
        actualStart: parseDateOrNull(j['actual_start']),
        actualEnd: parseDateOrNull(j['actual_end']),
        rooms: [for (final r in (j['rooms'] as List? ?? const [])) r as String],
        notes: j['notes'] as String?,
        dependsOn: [for (final d in (j['depends_on'] as List? ?? const [])) d as String],
      );

  final String id;
  final String phaseId;
  final String? parentId;
  final String code;
  final String name;
  final int position;
  final ActivityKind kind;
  final bool optional;
  final ActivityStatus status;
  final int progressPct;
  final String? ownerId;
  final DateTime plannedStart;
  final DateTime plannedEnd;
  final DateTime? actualStart;
  final DateTime? actualEnd;
  final List<String> rooms;
  final String? notes;
  final List<String> dependsOn;

  /// Planned duration in calendar days, inclusive.
  int get days => plannedEnd.difference(plannedStart).inDays + 1;

  bool get isClosed => status == ActivityStatus.done || status == ActivityStatus.skipped;

  bool isOverdue(DateTime today) => !isClosed && plannedEnd.isBefore(dateOnly(today));
}

class Phase {
  const Phase({required this.id, required this.name, required this.position, required this.activities});

  factory Phase.fromJson(Map<String, dynamic> j) => Phase(
        id: j['id'] as String,
        name: j['name'] as String,
        position: j['position'] as int,
        activities: [for (final a in (j['activities'] as List? ?? const [])) Activity.fromJson(a as Map<String, dynamic>)],
      );

  final String id;
  final String name;
  final int position;

  /// Top-level activities followed by their sub-tasks, in display order.
  final List<Activity> activities;

  List<Activity> get topLevel => [for (final a in activities) if (a.parentId == null) a];
}
