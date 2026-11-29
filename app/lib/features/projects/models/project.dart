import '../../firm/models/app_role.dart';
import 'activity.dart';

enum ProjectType {
  residential('residential'),
  commercial('commercial'),
  office('office'),
  retail('retail'),
  hospitality('hospitality');

  const ProjectType(this.db);

  final String db;

  static ProjectType fromDb(String v) => values.firstWhere((t) => t.db == v);
}

enum ProjectStatus {
  planning('planning'),
  active('active'),
  onHold('on_hold'),
  completed('completed'),
  archived('archived');

  const ProjectStatus(this.db);

  final String db;

  static ProjectStatus fromDb(String v) => values.firstWhere((s) => s.db == v);

  /// Counts toward the plan's active-project limit.
  bool get usesSlot => this == planning || this == active || this == onHold;
}

enum Health {
  green,
  amber,
  red;

  static Health fromDb(String v) => values.firstWhere((h) => h.name == v);
}

class ProjectSummary {
  const ProjectSummary({
    required this.id,
    required this.name,
    required this.status,
    required this.type,
    required this.clientName,
    required this.startDate,
    required this.targetDate,
    required this.pctComplete,
    required this.health,
    required this.openIssues,
    required this.openSnags,
  });

  factory ProjectSummary.fromJson(Map<String, dynamic> j) => ProjectSummary(
        id: j['id'] as String,
        name: j['name'] as String,
        status: ProjectStatus.fromDb(j['status'] as String),
        type: ProjectType.fromDb(j['type'] as String),
        clientName: j['client_name'] as String?,
        startDate: parseDate(j['start_date'] as String),
        targetDate: parseDateOrNull(j['target_date']),
        pctComplete: j['pct_complete'] as int,
        health: Health.fromDb(j['health'] as String),
        openIssues: j['open_issues'] as int,
        openSnags: j['open_snags'] as int,
      );

  final String id;
  final String name;
  final ProjectStatus status;
  final ProjectType type;
  final String? clientName;
  final DateTime startDate;
  final DateTime? targetDate;
  final int pctComplete;
  final Health health;
  final int openIssues;
  final int openSnags;
}

class ProjectMember {
  const ProjectMember({required this.userId, this.fullName, this.email, this.phone, required this.roles});

  factory ProjectMember.fromJson(Map<String, dynamic> j) => ProjectMember(
        userId: j['user_id'] as String,
        fullName: j['full_name'] as String?,
        email: j['email'] as String?,
        phone: j['phone'] as String?,
        roles: [for (final r in (j['roles'] as List? ?? const [])) AppRole.fromDb(r as String)],
      );

  final String userId;
  final String? fullName;
  final String? email;
  final String? phone;
  final List<AppRole> roles;

  String get displayName => fullName ?? email ?? phone ?? userId;
}

/// Editable project fields, as sent to `create_project` / `update_project`.
class ProjectDetails {
  const ProjectDetails({
    this.clientName,
    this.clientPhone,
    this.clientEmail,
    this.siteAddress,
    this.lat,
    this.lng,
    this.geofenceM = 70,
    this.type = ProjectType.residential,
    this.areaSqft,
    this.budgetPaise,
    required this.startDate,
    this.targetDate,
  });

  final String? clientName;
  final String? clientPhone;
  final String? clientEmail;
  final String? siteAddress;
  final double? lat;
  final double? lng;
  final int geofenceM;
  final ProjectType type;
  final double? areaSqft;
  final int? budgetPaise;
  final DateTime startDate;
  final DateTime? targetDate;

  Map<String, dynamic> toJson() => {
        'client_name': clientName,
        'client_phone': clientPhone,
        'client_email': clientEmail,
        'site_address': siteAddress,
        'lat': lat,
        'lng': lng,
        'geofence_m': geofenceM,
        'type': type.db,
        'area_sqft': areaSqft,
        'budget_paise': budgetPaise,
        'start_date': dbDate(startDate),
        'target_date': targetDate == null ? null : dbDate(targetDate!),
      };
}

class ProjectDetail {
  const ProjectDetail({
    required this.id,
    required this.firmId,
    required this.name,
    required this.status,
    required this.details,
    required this.pctComplete,
    required this.health,
    required this.canManage,
    this.canViewMoney = true,
    required this.members,
    required this.phases,
  });

  factory ProjectDetail.fromJson(Map<String, dynamic> j) => ProjectDetail(
        id: j['id'] as String,
        firmId: j['firm_id'] as String,
        name: j['name'] as String,
        status: ProjectStatus.fromDb(j['status'] as String),
        details: ProjectDetails(
          clientName: j['client_name'] as String?,
          clientPhone: j['client_phone'] as String?,
          clientEmail: j['client_email'] as String?,
          siteAddress: j['site_address'] as String?,
          lat: (j['lat'] as num?)?.toDouble(),
          lng: (j['lng'] as num?)?.toDouble(),
          geofenceM: (j['geofence_m'] as int?) ?? 70,
          type: ProjectType.fromDb(j['type'] as String),
          areaSqft: (j['area_sqft'] as num?)?.toDouble(),
          budgetPaise: (j['budget_paise'] as num?)?.toInt(),
          startDate: parseDate(j['start_date'] as String),
          targetDate: parseDateOrNull(j['target_date']),
        ),
        pctComplete: j['pct_complete'] as int,
        health: Health.fromDb(j['health'] as String),
        canManage: j['can_manage'] as bool,
        canViewMoney: (j['can_view_money'] as bool?) ?? false,
        members: [for (final m in (j['members'] as List? ?? const [])) ProjectMember.fromJson(m as Map<String, dynamic>)],
        phases: [for (final p in (j['phases'] as List? ?? const [])) Phase.fromJson(p as Map<String, dynamic>)],
      );

  final String id;
  final String firmId;
  final String name;
  final ProjectStatus status;
  final ProjectDetails details;
  final int pctComplete;
  final Health health;
  final bool canManage;

  /// Budget and variation amounts are visible (managers, or roles with money.view).
  final bool canViewMoney;
  final List<ProjectMember> members;
  final List<Phase> phases;

  String? get clientName => details.clientName;
  int? get budgetPaise => details.budgetPaise;
  DateTime get startDate => details.startDate;
  DateTime? get targetDate => details.targetDate;

  Iterable<Activity> get allActivities => phases.expand((p) => p.activities);

  Activity? activityById(String id) {
    for (final a in allActivities) {
      if (a.id == id) return a;
    }
    return null;
  }

  ProjectMember? memberById(String? id) {
    for (final m in members) {
      if (m.userId == id) return m;
    }
    return null;
  }
}
