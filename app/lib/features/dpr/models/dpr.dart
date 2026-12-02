export '../../labour/models/labour.dart' show dbDay;

DateTime? _tsOrNull(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();
double _num(Object? v) => (v as num?)?.toDouble() ?? 0;
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
List<Map<String, dynamic>> _list(Object? v) => [for (final r in (v as List?) ?? const []) r as Map<String, dynamic>];

enum DprStatus {
  draft('draft'),
  submitted('submitted');

  const DprStatus(this.db);

  final String db;

  static DprStatus fromDb(String v) => values.firstWhere((s) => s.db == v);
}

/// The text fields a person types into a DPR (everything else is gathered from other modules).
class DprFields {
  const DprFields({
    this.workDone = '',
    this.manpowerNote = '',
    this.hindrances = '',
    this.safety = '',
    this.tomorrowNote = '',
    this.weather = '',
  });

  /// A short summary of the day's work (the AI DPR draft fills it).
  final String workDone;
  final String manpowerNote;
  final String hindrances;
  final String safety;
  final String tomorrowNote;
  final String weather;

  factory DprFields.fromJson(Map<String, dynamic> j) => DprFields(
        workDone: j['work_done'] as String? ?? '',
        manpowerNote: j['manpower_note'] as String? ?? '',
        hindrances: j['hindrances'] as String? ?? '',
        safety: j['safety'] as String? ?? '',
        tomorrowNote: j['tomorrow_note'] as String? ?? '',
        weather: j['weather'] as String? ?? '',
      );

  Map<String, String> toJson() => {
        'work_done': workDone,
        'manpower_note': manpowerNote,
        'hindrances': hindrances,
        'safety': safety,
        'tomorrow_note': tomorrowNote,
        'weather': weather,
      };

  @override
  bool operator ==(Object other) =>
      other is DprFields &&
      other.workDone == workDone &&
      other.manpowerNote == manpowerNote &&
      other.hindrances == hindrances &&
      other.safety == safety &&
      other.tomorrowNote == tomorrowNote &&
      other.weather == weather;

  @override
  int get hashCode => Object.hash(workDone, manpowerNote, hindrances, safety, tomorrowNote, weather);
}

/// One person (or chowk group) in the manpower section. [kind]: worker | contractor | chowk.
class ManpowerRow {
  const ManpowerRow({required this.name, required this.kind, required this.planned, this.dayType});

  final String name;
  final String kind;
  final bool planned;
  final String? dayType;

  factory ManpowerRow.fromJson(Map<String, dynamic> j) => ManpowerRow(
        name: j['name'] as String? ?? '',
        kind: j['kind'] as String? ?? 'worker',
        planned: j['planned'] as bool? ?? false,
        dayType: j['day_type'] as String?,
      );
}

class Manpower {
  const Manpower({required this.planned, required this.present, required this.rows});

  final int planned;
  final int present;
  final List<ManpowerRow> rows;

  factory Manpower.fromJson(Map<String, dynamic>? j) => Manpower(
        planned: _int(j?['planned']),
        present: _int(j?['present']),
        rows: [for (final r in _list(j?['rows'])) ManpowerRow.fromJson(r)],
      );
}

/// One activity progress update that day.
class WorkRow {
  const WorkRow({
    required this.activityCode,
    required this.activityName,
    required this.status,
    required this.progressPct,
    required this.photoCount,
    this.note,
    this.author,
  });

  final String? activityCode;
  final String activityName;
  final String? status;
  final int progressPct;
  final String? note;
  final String? author;
  final int photoCount;

  factory WorkRow.fromJson(Map<String, dynamic> j) => WorkRow(
        activityCode: j['activity_code'] as String?,
        activityName: j['activity_name'] as String? ?? '',
        status: j['status'] as String?,
        progressPct: _int(j['progress_pct']),
        note: j['note'] as String?,
        author: j['author'] as String?,
        photoCount: _int(j['photo_count']),
      );
}

/// Material received (a delivery) or used (a consumption movement, which has an [id] to delete it by).
class StockRow {
  const StockRow({required this.item, required this.unit, required this.qty, this.id, this.note, this.requestNumber});

  final String? id;
  final String item;
  final String unit;
  final double qty;
  final String? note;
  final int? requestNumber;

  factory StockRow.fromJson(Map<String, dynamic> j) => StockRow(
        id: j['id'] as String?,
        item: j['item'] as String? ?? '',
        unit: j['unit'] as String? ?? '',
        qty: _num(j['qty']),
        note: j['note'] as String?,
        requestNumber: (j['request_number'] as num?)?.toInt(),
      );
}

class IssueRow {
  const IssueRow({required this.title, required this.status, this.owner, this.raisedToday = false});

  final String title;
  final String status;
  final String? owner;
  final bool raisedToday;

  factory IssueRow.fromJson(Map<String, dynamic> j) => IssueRow(
        title: j['title'] as String? ?? '',
        status: j['status'] as String? ?? '',
        owner: j['owner'] as String?,
        raisedToday: j['raised_today'] as bool? ?? false,
      );
}

/// Someone planned for a day. [kind]: worker | contractor | chowk.
class PlanRow {
  const PlanRow({required this.name, required this.kind});

  final String name;
  final String kind;

  factory PlanRow.fromJson(Map<String, dynamic> j) =>
      PlanRow(name: j['name'] as String? ?? '', kind: j['kind'] as String? ?? 'worker');
}

/// A transport request needed that day.
class DprTransportRow {
  const DprTransportRow({required this.number, required this.title, required this.status, this.kind});

  final int number;
  final String title;
  final String? kind;
  final String status;

  factory DprTransportRow.fromJson(Map<String, dynamic> j) => DprTransportRow(
        number: _int(j['number']),
        title: j['title'] as String? ?? '',
        kind: j['kind'] as String?,
        status: j['status'] as String? ?? '',
      );
}

class DprSections {
  const DprSections({
    required this.manpower,
    this.work = const [],
    this.received = const [],
    this.used = const [],
    this.issues = const [],
    this.tomorrow = const [],
    this.transport = const [],
  });

  final Manpower manpower;
  final List<WorkRow> work;
  final List<StockRow> received;
  final List<StockRow> used;
  final List<IssueRow> issues;
  final List<PlanRow> tomorrow;
  final List<DprTransportRow> transport;

  factory DprSections.fromJson(Map<String, dynamic>? j) => DprSections(
        manpower: Manpower.fromJson(j?['manpower'] as Map<String, dynamic>?),
        work: [for (final r in _list(j?['work'])) WorkRow.fromJson(r)],
        received: [for (final r in _list(j?['received'])) StockRow.fromJson(r)],
        used: [for (final r in _list(j?['used'])) StockRow.fromJson(r)],
        issues: [for (final r in _list(j?['issues'])) IssueRow.fromJson(r)],
        tomorrow: [for (final r in _list(j?['tomorrow'])) PlanRow.fromJson(r)],
        transport: [for (final r in _list(j?['transport'])) DprTransportRow.fromJson(r)],
      );
}

/// A project-day's report, as `get_dpr` returns it. [id] is null until it is first saved.
class Dpr {
  const Dpr({
    required this.projectId,
    required this.date,
    required this.status,
    required this.fields,
    required this.sections,
    this.id,
    this.sharedWithClient = false,
    this.submittedByName,
    this.submittedAt,
  });

  final String? id;
  final String projectId;
  final DateTime date;
  final DprStatus status;
  final DprFields fields;
  final bool sharedWithClient;
  final String? submittedByName;
  final DateTime? submittedAt;
  final DprSections sections;

  bool get submitted => status == DprStatus.submitted;

  factory Dpr.fromJson(Map<String, dynamic> j) => Dpr(
        id: j['id'] as String?,
        projectId: j['project_id'] as String,
        date: DateTime.parse(j['date'] as String),
        status: DprStatus.fromDb(j['status'] as String? ?? 'draft'),
        fields: DprFields.fromJson(j),
        sharedWithClient: j['shared_with_client'] as bool? ?? false,
        submittedByName: j['submitted_by_name'] as String?,
        submittedAt: _tsOrNull(j['submitted_at']),
        sections: DprSections.fromJson(j['sections'] as Map<String, dynamic>?),
      );
}

/// A row of `list_dprs`.
class DprListRow {
  const DprListRow({
    required this.id,
    required this.date,
    required this.status,
    required this.sharedWithClient,
    required this.planned,
    required this.present,
  });

  final String id;
  final DateTime date;
  final DprStatus status;
  final bool sharedWithClient;
  final int planned;
  final int present;

  factory DprListRow.fromJson(Map<String, dynamic> j) => DprListRow(
        id: j['id'] as String,
        date: DateTime.parse(j['date'] as String),
        status: DprStatus.fromDb(j['status'] as String),
        sharedWithClient: j['shared_with_client'] as bool? ?? false,
        planned: _int(j['planned']),
        present: _int(j['present']),
      );
}
