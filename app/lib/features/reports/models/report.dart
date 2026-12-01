import '../../projects/models/project.dart' show Health;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
int? _intOrNull(Object? v) => (v as num?)?.toInt();
List<Map<String, dynamic>> _list(Object? v) => [for (final r in (v as List?) ?? const []) r as Map<String, dynamic>];
List<String> _strings(Object? v) => [for (final s in (v as List?) ?? const []) s?.toString() ?? ''];

enum ReportKind {
  projectSummary('project_summary'),
  spend('spend'),
  payments('payments'),
  attendance('attendance'),
  dpr('dpr');

  const ReportKind(this.db);

  final String db;

  static ReportKind fromDb(String v) => values.firstWhere((k) => k.db == v);

  /// The kinds that can be emailed on a schedule.
  static const schedulable = [dpr, projectSummary, payments];
}

enum ReportFrequency {
  daily('daily'),
  weekly('weekly'),
  monthly('monthly');

  const ReportFrequency(this.db);

  final String db;

  static ReportFrequency fromDb(String v) => values.firstWhere((f) => f.db == v);
}

/// The one report shape (`report_table`): already formatted text cells. Feeds PDF and Excel alike.
class ReportTable {
  const ReportTable({required this.title, required this.subtitle, required this.columns, required this.rows, this.totals});

  final String title;
  final String subtitle;
  final List<String> columns;
  final List<List<String>> rows;
  final List<String>? totals;

  factory ReportTable.fromJson(Map<String, dynamic> j) => ReportTable(
        title: j['title'] as String? ?? '',
        subtitle: j['subtitle'] as String? ?? '',
        columns: _strings(j['columns']),
        rows: [for (final r in (j['rows'] as List?) ?? const []) _strings(r)],
        totals: j['totals'] == null ? null : _strings(j['totals']),
      );
}

class ReportSchedule {
  const ReportSchedule({
    required this.kind,
    required this.frequency,
    required this.recipients,
    this.id,
    this.projectId,
    this.sendHour = 7,
    this.active = true,
    this.createdAt,
  });

  final String? id;
  final ReportKind kind;
  final ReportFrequency frequency;
  final String? projectId;
  final List<String> recipients;

  /// IST hour, 0–23.
  final int sendHour;
  final bool active;
  final DateTime? createdAt;

  factory ReportSchedule.fromJson(Map<String, dynamic> j) => ReportSchedule(
        id: j['id'] as String?,
        kind: ReportKind.fromDb(j['kind'] as String),
        frequency: ReportFrequency.fromDb(j['frequency'] as String),
        projectId: j['project_id'] as String?,
        recipients: _strings(j['recipients']),
        sendHour: _int(j['send_hour']),
        active: j['active'] as bool? ?? true,
        createdAt: j['created_at'] == null ? null : DateTime.parse(j['created_at'] as String).toLocal(),
      );

  /// The `p` argument of `upsert_report_schedule`.
  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.db,
        'frequency': frequency.db,
        'project_id': projectId,
        'recipients': recipients,
        'send_hour': sendHour,
        'active': active,
      };
}

// ---------------------------------------------------------------- dashboards

class DashProject {
  const DashProject({required this.id, required this.name, required this.health, required this.pct, this.budgetPaise, this.spentPaise});

  final String id;
  final String name;
  final Health health;
  final int pct;

  /// Null without money rights.
  final int? budgetPaise;
  final int? spentPaise;

  factory DashProject.fromJson(Map<String, dynamic> j) => DashProject(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        health: Health.fromDb(j['health'] as String? ?? 'green'),
        pct: _int(j['pct']),
        budgetPaise: _intOrNull(j['budget_paise']),
        spentPaise: _intOrNull(j['spent_paise']),
      );
}

class DashApprovals {
  const DashApprovals({this.materialRequests = 0, this.transportRequests = 0, this.expenses = 0, this.contractorRequests = 0});

  final int materialRequests;
  final int transportRequests;
  final int expenses;
  final int contractorRequests;

  int get total => materialRequests + transportRequests + expenses + contractorRequests;

  factory DashApprovals.fromJson(Map<String, dynamic>? j) => DashApprovals(
        materialRequests: _int(j?['material_requests']),
        transportRequests: _int(j?['transport_requests']),
        expenses: _int(j?['expenses']),
        contractorRequests: _int(j?['contractor_requests']),
      );
}

/// A material or transport request pending approval for more than 48 h. [kind]: material | transport.
class WaitingRow {
  const WaitingRow({required this.kind, required this.id, required this.number, required this.title, required this.days});

  final String kind;
  final String id;
  final int number;
  final String title;
  final int days;

  factory WaitingRow.fromJson(Map<String, dynamic> j) => WaitingRow(
        kind: j['kind'] as String? ?? 'material',
        id: j['id'] as String? ?? '',
        number: _int(j['number']),
        title: j['title'] as String? ?? '',
        days: _int(j['days']),
      );
}

class OwnerDash {
  const OwnerDash({
    required this.projects,
    required this.approvals,
    required this.waiting,
    this.vendorDue7dPaise,
    this.clientBalanceDuePaise,
    this.toConfirm,
    this.expensesMonthPaise,
    this.expensesToApprove = 0,
    this.stockLow = 0,
  });

  final List<DashProject> projects;

  /// Null without money rights.
  final int? vendorDue7dPaise;
  final int? clientBalanceDuePaise;
  final int? toConfirm;
  final int? expensesMonthPaise;
  final int expensesToApprove;
  final DashApprovals approvals;
  final int stockLow;
  final List<WaitingRow> waiting;

  factory OwnerDash.fromJson(Map<String, dynamic> j) {
    final pay = j['payments'] as Map<String, dynamic>?;
    final exp = j['expenses'] as Map<String, dynamic>?;
    return OwnerDash(
      projects: [for (final r in _list(j['projects'])) DashProject.fromJson(r)],
      vendorDue7dPaise: _intOrNull(pay?['vendor_due_7d_paise']),
      clientBalanceDuePaise: _intOrNull(pay?['client_balance_due_paise']),
      toConfirm: _intOrNull(pay?['to_confirm']),
      expensesMonthPaise: _intOrNull(exp?['month_paise']),
      expensesToApprove: _int(exp?['to_approve']),
      approvals: DashApprovals.fromJson(j['approvals'] as Map<String, dynamic>?),
      stockLow: _int(j['stock_low']),
      waiting: [for (final r in _list(j['waiting_2d'])) WaitingRow.fromJson(r)],
    );
  }
}

class SlipRow {
  const SlipRow({
    required this.projectId,
    required this.project,
    required this.activityId,
    required this.code,
    required this.name,
    required this.plannedEnd,
    required this.daysLate,
  });

  final String projectId;
  final String project;
  final String activityId;
  final String? code;
  final String name;
  final DateTime plannedEnd;
  final int daysLate;

  factory SlipRow.fromJson(Map<String, dynamic> j) => SlipRow(
        projectId: j['project_id'] as String,
        project: j['project'] as String? ?? '',
        activityId: j['activity_id'] as String,
        code: j['code'] as String?,
        name: j['name'] as String? ?? '',
        plannedEnd: DateTime.parse(j['planned_end'] as String),
        daysLate: _int(j['days_late']),
      );
}

class PmDash {
  const PmDash({required this.projects, required this.slipping, required this.approvals});

  final List<DashProject> projects;
  final List<SlipRow> slipping;
  final DashApprovals approvals;

  factory PmDash.fromJson(Map<String, dynamic> j) => PmDash(
        projects: [for (final r in _list(j['projects'])) DashProject.fromJson(r)],
        slipping: [for (final r in _list(j['slipping'])) SlipRow.fromJson(r)],
        approvals: DashApprovals.fromJson(j['approvals'] as Map<String, dynamic>?),
      );
}

/// Someone planned today on one of the caller's projects. [kind]: worker | contractor | chowk.
class TodayPlanRow {
  const TodayPlanRow({required this.projectId, required this.project, required this.name, required this.kind});

  final String projectId;
  final String project;
  final String name;
  final String kind;

  factory TodayPlanRow.fromJson(Map<String, dynamic> j) => TodayPlanRow(
        projectId: j['project_id'] as String,
        project: j['project'] as String? ?? '',
        name: j['name'] as String? ?? '',
        kind: j['kind'] as String? ?? 'worker',
      );
}

class OpenIssueRow {
  const OpenIssueRow({required this.projectId, required this.project, required this.id, required this.title, required this.daysOpen});

  final String projectId;
  final String project;
  final String id;
  final String title;
  final int daysOpen;

  factory OpenIssueRow.fromJson(Map<String, dynamic> j) => OpenIssueRow(
        projectId: j['project_id'] as String,
        project: j['project'] as String? ?? '',
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        daysOpen: _int(j['days_open']),
      );
}

class SiteDash {
  const SiteDash({required this.todayPlan, required this.planned, required this.present, required this.openIssues});

  final List<TodayPlanRow> todayPlan;
  final int planned;
  final int present;
  final List<OpenIssueRow> openIssues;

  factory SiteDash.fromJson(Map<String, dynamic> j) {
    final att = j['attendance'] as Map<String, dynamic>?;
    return SiteDash(
      todayPlan: [for (final r in _list(j['today_plan'])) TodayPlanRow.fromJson(r)],
      planned: _int(att?['planned']),
      present: _int(att?['present']),
      openIssues: [for (final r in _list(j['open_issues'])) OpenIssueRow.fromJson(r)],
    );
  }
}

class AccountsDash {
  const AccountsDash({
    this.vendorOutstandingPaise,
    this.vendorOverduePaise,
    this.clientBalanceDuePaise,
    this.unverifiedVendor = 0,
    this.unverifiedLabour = 0,
    this.gstMissing = 0,
    this.billPendingRequests = 0,
  });

  /// Null without money rights.
  final int? vendorOutstandingPaise;
  final int? vendorOverduePaise;
  final int? clientBalanceDuePaise;
  final int unverifiedVendor;
  final int unverifiedLabour;
  final int gstMissing;
  final int billPendingRequests;

  factory AccountsDash.fromJson(Map<String, dynamic> j) {
    final dues = j['dues'] as Map<String, dynamic>?;
    final unv = j['unverified'] as Map<String, dynamic>?;
    final miss = j['bills_missing'] as Map<String, dynamic>?;
    return AccountsDash(
      vendorOutstandingPaise: _intOrNull(dues?['vendor_outstanding_paise']),
      vendorOverduePaise: _intOrNull(dues?['vendor_overdue_paise']),
      clientBalanceDuePaise: _intOrNull(dues?['client_balance_due_paise']),
      unverifiedVendor: _int(unv?['vendor']),
      unverifiedLabour: _int(unv?['labour']),
      gstMissing: _int(miss?['gst_missing']),
      billPendingRequests: _int(miss?['bill_pending_requests']),
    );
  }
}

/// `dashboard(firm)`: a section per role the caller holds; the others are null.
class Dashboard {
  const Dashboard({this.owner, this.pm, this.site, this.accounts});

  final OwnerDash? owner;
  final PmDash? pm;
  final SiteDash? site;
  final AccountsDash? accounts;

  bool get isEmpty => owner == null && pm == null && site == null && accounts == null;

  factory Dashboard.fromJson(Map<String, dynamic> j) => Dashboard(
        owner: j['owner'] == null ? null : OwnerDash.fromJson(j['owner'] as Map<String, dynamic>),
        pm: j['pm'] == null ? null : PmDash.fromJson(j['pm'] as Map<String, dynamic>),
        site: j['site'] == null ? null : SiteDash.fromJson(j['site'] as Map<String, dynamic>),
        accounts: j['accounts'] == null ? null : AccountsDash.fromJson(j['accounts'] as Map<String, dynamic>),
      );
}
