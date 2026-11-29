/// Firm subscription status. Values match `public.firm_status`.
enum FirmStatus {
  trial('trial'),
  active('active'),
  pastDue('past_due'),
  suspended('suspended'),
  freeForever('free_forever');

  const FirmStatus(this.db);

  final String db;

  static FirmStatus fromDb(String value) => FirmStatus.values.firstWhere((s) => s.db == value);
}

/// What a firm may write right now. Values match `public.firm_write_mode`.
enum WriteMode {
  full('full'),
  freeRolesOnly('free_roles_only'),
  none('none');

  const WriteMode(this.db);

  final String db;

  static WriteMode fromDb(String value) => WriteMode.values.firstWhere((m) => m.db == value);
}

/// One row of `public.firm_status_summary`.
class FirmStatusSummary {
  const FirmStatusSummary({
    required this.status,
    required this.writeMode,
    required this.planId,
    required this.trialEndsAt,
    required this.graceEndsAt,
    required this.coreUsers,
    required this.coreUserLimit,
    this.activeProjects = 0,
    this.activeProjectLimit,
  });

  factory FirmStatusSummary.fromJson(Map<String, dynamic> j) => FirmStatusSummary(
        status: FirmStatus.fromDb(j['status'] as String),
        writeMode: WriteMode.fromDb(j['write_mode'] as String),
        planId: j['plan_id'] as String,
        trialEndsAt: DateTime.parse(j['trial_ends_at'] as String).toLocal(),
        graceEndsAt: j['grace_ends_at'] == null ? null : DateTime.parse(j['grace_ends_at'] as String).toLocal(),
        coreUsers: j['core_users'] as int,
        coreUserLimit: j['core_user_limit'] as int?,
        activeProjects: (j['active_projects'] as int?) ?? 0,
        activeProjectLimit: j['active_project_limit'] as int?,
      );

  final FirmStatus status;
  final WriteMode writeMode;
  final String planId;
  final DateTime trialEndsAt;
  final DateTime? graceEndsAt;
  final int coreUsers;

  /// Null means unlimited (free-forever).
  final int? coreUserLimit;

  /// Projects counting toward the plan limit (planning, active, on hold).
  final int activeProjects;

  /// Null means unlimited (free-forever).
  final int? activeProjectLimit;
}
