enum PayType {
  daily('daily'),
  monthly('monthly');

  const PayType(this.db);
  final String db;
  static PayType fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum PunchKind {
  punchIn('in'),
  punchOut('out');

  const PunchKind(this.db);
  final String db;
  static PunchKind fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum AttendanceDayType {
  present('present'),
  half('half'),
  present15('present_1_5'),
  present2('present_2'),
  presentOt('present_ot'),
  paidLeave('paid_leave'),
  weekOff('week_off'),
  holiday('holiday'),
  absent('absent'),
  missedPunchOut('missed_punch_out');

  const AttendanceDayType(this.db);
  final String db;
  static AttendanceDayType fromDb(String v) => values.firstWhere((e) => e.db == v);

  /// Paid units, as the server counts them (OT is paid on top once approved).
  double unitsFor(PayType pay) => switch (this) {
        present || presentOt => 1,
        half || missedPunchOut => 0.5,
        present15 => 1.5,
        present2 => 2,
        paidLeave || weekOff || holiday => pay == PayType.monthly ? 1 : 0,
        absent => 0,
      };
}

enum PaymentParty {
  worker('worker'),
  contractor('contractor'),
  chowk('chowk');

  const PaymentParty(this.db);
  final String db;
  static PaymentParty fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum PaymentKind {
  wage('wage'),
  advance('advance'),
  contractorRequest('contractor_request'),
  chowk('chowk'),
  salary('salary');

  const PaymentKind(this.db);
  final String db;
  static PaymentKind fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum PaymentStatus {
  requested('requested'),
  pending('pending'),
  pendingVerification('pending_verification'),
  confirmed('confirmed'),
  rejected('rejected');

  const PaymentStatus(this.db);
  final String db;
  static PaymentStatus fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum PayMode {
  bank('bank'),
  upi('upi'),
  cash('cash'),
  cheque('cheque');

  const PayMode(this.db);
  final String db;
  static PayMode fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum ContractorRequestKind {
  material('material'),
  smallWork('small_work'),
  contract('contract');

  const ContractorRequestKind(this.db);
  final String db;
  static ContractorRequestKind fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum RequestStage {
  running('running'),
  finalBill('final');

  const RequestStage(this.db);
  final String db;
  static RequestStage fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum SalarySheetStatus {
  draft('draft'),
  approved('approved'),
  paid('paid');

  const SalarySheetStatus(this.db);
  final String db;
  static SalarySheetStatus fromDb(String v) => values.firstWhere((e) => e.db == v);
}

DateTime _date(Object? v) => DateTime.parse(v as String);
DateTime _ts(Object? v) => DateTime.parse(v as String).toLocal();
int? _int(Object? v) => (v as num?)?.toInt();

/// "2026-11-02" for RPC date parameters.
String dbDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A worker or a contractor.
sealed class Person {
  const Person({required this.id, required this.name, this.phone, this.trade, this.userId, this.active = true});

  factory Person.fromJson(Map<String, dynamic> j) => j['kind'] == 'contractor' ? Contractor.fromJson(j) : Worker.fromJson(j);

  final String id;
  final String name;
  final String? phone;
  final String? trade;
  final String? userId;
  final bool active;
}

class Worker extends Person {
  const Worker({
    required super.id,
    required super.name,
    super.phone,
    super.trade,
    super.userId,
    super.active,
    required this.payType,
    this.dailyWagePaise,
    this.monthlySalaryPaise,
    this.otRatePaise,
    this.allowancesPaise,
    this.deductionsPaise,
    this.maxAdvancePaise,
    this.weeklyOff = const [0],
    this.contractorId,
    this.contractorName,
    this.canViewPay = false,
  });

  factory Worker.fromJson(Map<String, dynamic> j) => Worker(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String?,
        trade: j['trade'] as String?,
        userId: j['user_id'] as String?,
        active: j['active'] as bool? ?? true,
        payType: PayType.fromDb(j['pay_type'] as String? ?? 'daily'),
        dailyWagePaise: _int(j['daily_wage_paise']),
        monthlySalaryPaise: _int(j['monthly_salary_paise']),
        otRatePaise: _int(j['ot_rate_paise']),
        allowancesPaise: _int(j['allowances_paise']),
        deductionsPaise: _int(j['deductions_paise']),
        maxAdvancePaise: _int(j['max_advance_paise']),
        weeklyOff: [for (final d in (j['weekly_off'] as List? ?? const [0])) (d as num).toInt()],
        contractorId: j['contractor_id'] as String?,
        contractorName: j['contractor_name'] as String?,
        canViewPay: j['can_view_pay'] as bool? ?? false,
      );

  final PayType payType;
  final int? dailyWagePaise;
  final int? monthlySalaryPaise;
  final int? otRatePaise;
  final int? allowancesPaise;
  final int? deductionsPaise;
  final int? maxAdvancePaise;
  final List<int> weeklyOff;
  final String? contractorId;
  final String? contractorName;
  final bool canViewPay;
}

class Contractor extends Person {
  const Contractor({required super.id, required super.name, super.phone, super.trade, super.userId, super.active});

  factory Contractor.fromJson(Map<String, dynamic> j) => Contractor(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String?,
        trade: j['trade'] as String?,
        userId: j['user_id'] as String?,
        active: j['active'] as bool? ?? true,
      );
}

class LabourProfile {
  const LabourProfile({this.workerId, this.contractorId, required this.name});

  factory LabourProfile.fromJson(Map<String, dynamic> j) =>
      LabourProfile(workerId: j['worker_id'] as String?, contractorId: j['contractor_id'] as String?, name: j['name'] as String);

  final String? workerId;
  final String? contractorId;
  final String name;

  bool get isContractor => contractorId != null && workerId == null;

  Map<String, Object?> toJson() => {'worker_id': workerId, 'contractor_id': contractorId, 'name': name};
}

class DaySummary {
  const DaySummary({required this.date, required this.dayType, this.projectId, this.flagged = false});

  factory DaySummary.fromJson(Map<String, dynamic> j) => DaySummary(
        date: _date(j['date']),
        dayType: AttendanceDayType.fromDb(j['day_type'] as String),
        projectId: j['project_id'] as String?,
        flagged: j['flagged'] as bool? ?? false,
      );

  final DateTime date;
  final AttendanceDayType dayType;
  final String? projectId;
  final bool flagged;

  Map<String, Object?> toJson() =>
      {'date': dbDay(date), 'day_type': dayType.db, 'project_id': projectId, 'flagged': flagged};
}

class OpenPunch {
  const OpenPunch({required this.id, required this.at, required this.projectId});

  factory OpenPunch.fromJson(Map<String, dynamic> j) =>
      OpenPunch(id: j['id'] as String, at: _ts(j['at']), projectId: j['project_id'] as String);

  final String id;
  final DateTime at;
  final String projectId;

  Map<String, Object?> toJson() => {'id': id, 'at': at.toUtc().toIso8601String(), 'project_id': projectId};
}

class MyAttendance {
  const MyAttendance({
    this.workerId,
    this.contractorId,
    required this.days,
    this.openPunch,
    this.earnedPaise = 0,
    this.paidPaise = 0,
    this.inProcessPaise = 0,
    this.advancePaise = 0,
  });

  factory MyAttendance.fromJson(Map<String, dynamic> j) => MyAttendance(
        workerId: j['worker_id'] as String?,
        contractorId: j['contractor_id'] as String?,
        days: [for (final d in (j['days'] as List? ?? const [])) DaySummary.fromJson(d as Map<String, dynamic>)],
        openPunch: j['open_punch'] == null ? null : OpenPunch.fromJson(j['open_punch'] as Map<String, dynamic>),
        earnedPaise: _int(j['earned_paise']) ?? 0,
        paidPaise: _int(j['paid_paise']) ?? 0,
        inProcessPaise: _int(j['in_process_paise']) ?? 0,
        advancePaise: _int(j['advance_paise']) ?? 0,
      );

  final String? workerId;
  final String? contractorId;
  final List<DaySummary> days;
  final OpenPunch? openPunch;
  final int earnedPaise;
  final int paidPaise;
  final int inProcessPaise;
  final int advancePaise;

  bool get isContractor => contractorId != null && workerId == null;

  Map<String, Object?> toJson() => {
        'worker_id': workerId,
        'contractor_id': contractorId,
        'days': [for (final d in days) d.toJson()],
        'open_punch': openPunch?.toJson(),
        'earned_paise': earnedPaise,
        'paid_paise': paidPaise,
        'in_process_paise': inProcessPaise,
        'advance_paise': advancePaise,
      };
}

class BoardPunch {
  const BoardPunch({
    required this.id,
    required this.kind,
    required this.at,
    this.offSite = false,
    this.wrongSite = false,
    this.noFix = false,
    this.distanceM,
    this.headcount,
    this.headcountConfirmed,
    this.crew = false,
  });

  factory BoardPunch.fromJson(Map<String, dynamic> j) => BoardPunch(
        id: j['id'] as String,
        kind: PunchKind.fromDb(j['kind'] as String),
        at: _ts(j['at']),
        offSite: j['off_site'] as bool? ?? false,
        wrongSite: j['wrong_site'] as bool? ?? false,
        noFix: j['no_fix'] as bool? ?? false,
        distanceM: _int(j['distance_m']),
        headcount: _int(j['headcount']),
        headcountConfirmed: _int(j['headcount_confirmed']),
        crew: j['crew'] as bool? ?? false,
      );

  final String id;
  final PunchKind kind;
  final DateTime at;
  final bool offSite;
  final bool wrongSite;
  final bool noFix;
  final int? distanceM;
  final int? headcount;
  final int? headcountConfirmed;
  final bool crew;
}

class BoardDay {
  const BoardDay({required this.id, required this.dayType, this.otHours, this.otApproved = false, this.flagged = false});

  factory BoardDay.fromJson(Map<String, dynamic> j) => BoardDay(
        id: j['id'] as String,
        dayType: AttendanceDayType.fromDb(j['day_type'] as String),
        otHours: (j['ot_hours'] as num?)?.toDouble(),
        otApproved: j['ot_approved'] as bool? ?? false,
        flagged: j['flagged'] as bool? ?? false,
      );

  final String id;
  final AttendanceDayType dayType;

  /// Null when the caller isn't an office role.
  final double? otHours;
  final bool otApproved;
  final bool flagged;
}

class BoardRow {
  const BoardRow({this.workerId, this.contractorId, required this.name, this.planned = false, this.day, this.punches = const []});

  factory BoardRow.fromJson(Map<String, dynamic> j) => BoardRow(
        workerId: j['worker_id'] as String?,
        contractorId: j['contractor_id'] as String?,
        name: j['name'] as String? ?? '',
        planned: j['planned'] as bool? ?? false,
        day: j['day'] == null ? null : BoardDay.fromJson(j['day'] as Map<String, dynamic>),
        punches: [for (final p in (j['punches'] as List? ?? const [])) BoardPunch.fromJson(p as Map<String, dynamic>)],
      );

  final String? workerId;
  final String? contractorId;
  final String name;
  final bool planned;
  final BoardDay? day;
  final List<BoardPunch> punches;

  String get key => workerId ?? contractorId!;
}

class Payment {
  const Payment({
    required this.id,
    required this.party,
    this.workerId,
    this.contractorId,
    required this.kind,
    required this.status,
    required this.amountPaise,
    this.partyName,
    this.projectName,
    this.requestKind,
    this.stage,
    this.note,
    this.paidOn,
    this.mode,
    this.reference,
    this.markedByMe = false,
    required this.createdAt,
  });

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        id: j['id'] as String,
        party: PaymentParty.fromDb(j['party'] as String),
        workerId: j['worker_id'] as String?,
        contractorId: j['contractor_id'] as String?,
        kind: PaymentKind.fromDb(j['kind'] as String),
        status: PaymentStatus.fromDb(j['status'] as String),
        amountPaise: _int(j['amount_paise'])!,
        partyName: j['party_name'] as String?,
        projectName: j['project_name'] as String?,
        requestKind: j['request_kind'] == null ? null : ContractorRequestKind.fromDb(j['request_kind'] as String),
        stage: j['stage'] == null ? null : RequestStage.fromDb(j['stage'] as String),
        note: j['note'] as String?,
        paidOn: j['paid_on'] == null ? null : _date(j['paid_on']),
        mode: j['mode'] == null ? null : PayMode.fromDb(j['mode'] as String),
        reference: j['reference'] as String?,
        markedByMe: j['marked_by_me'] as bool? ?? false,
        createdAt: _ts(j['created_at']),
      );

  final String id;
  final PaymentParty party;
  final String? workerId;
  final String? contractorId;
  final PaymentKind kind;
  final PaymentStatus status;
  final int amountPaise;
  final String? partyName;
  final String? projectName;
  final ContractorRequestKind? requestKind;
  final RequestStage? stage;
  final String? note;
  final DateTime? paidOn;
  final PayMode? mode;
  final String? reference;
  final bool markedByMe;
  final DateTime createdAt;
}

class Balance {
  const Balance({required this.earned, required this.paid, required this.inProcess, required this.advance});

  factory Balance.fromJson(Map<String, dynamic> j) => Balance(
        earned: _int(j['earned']) ?? 0,
        paid: _int(j['paid']) ?? 0,
        inProcess: _int(j['in_process']) ?? 0,
        advance: _int(j['advance']) ?? 0,
      );

  final int earned;
  final int paid;
  final int inProcess;
  final int advance;

  /// What the firm still owes (negative when an advance is out).
  int get due => earned - paid - inProcess;
}

class SalaryLine {
  const SalaryLine({
    required this.workerId,
    required this.workerName,
    required this.paidUnits,
    required this.grossPaise,
    required this.otPaise,
    required this.allowancesPaise,
    required this.deductionsPaise,
    required this.advanceRecoveredPaise,
    required this.paidInMonthPaise,
    required this.netPaise,
  });

  factory SalaryLine.fromJson(Map<String, dynamic> j) => SalaryLine(
        workerId: j['worker_id'] as String,
        workerName: j['worker_name'] as String? ?? '',
        paidUnits: (j['paid_units'] as num? ?? 0).toDouble(),
        grossPaise: _int(j['gross_paise']) ?? 0,
        otPaise: _int(j['ot_paise']) ?? 0,
        allowancesPaise: _int(j['allowances_paise']) ?? 0,
        deductionsPaise: _int(j['deductions_paise']) ?? 0,
        advanceRecoveredPaise: _int(j['advance_recovered_paise']) ?? 0,
        paidInMonthPaise: _int(j['paid_in_month_paise']) ?? 0,
        netPaise: _int(j['net_paise']) ?? 0,
      );

  final String workerId;
  final String workerName;
  final double paidUnits;
  final int grossPaise;
  final int otPaise;
  final int allowancesPaise;
  final int deductionsPaise;
  final int advanceRecoveredPaise;
  final int paidInMonthPaise;
  final int netPaise;
}

class SalarySheet {
  const SalarySheet({required this.id, required this.month, required this.status, required this.lines});

  factory SalarySheet.fromJson(Map<String, dynamic> j) => SalarySheet(
        id: j['id'] as String,
        month: _date(j['month']),
        status: SalarySheetStatus.fromDb(j['status'] as String),
        lines: [for (final l in (j['lines'] as List? ?? const [])) SalaryLine.fromJson(l as Map<String, dynamic>)],
      );

  final String id;
  final DateTime month;
  final SalarySheetStatus status;
  final List<SalaryLine> lines;

  int get totalNetPaise => lines.fold(0, (s, l) => s + l.netPaise);
}

class PlanEntry {
  const PlanEntry({
    required this.projectId,
    required this.projectName,
    this.workerId,
    this.contractorId,
    this.personName,
    this.chowkTrade,
    this.chowkCount,
    this.note,
  });

  factory PlanEntry.fromJson(Map<String, dynamic> j) => PlanEntry(
        projectId: j['project_id'] as String,
        projectName: j['project_name'] as String? ?? '',
        workerId: j['worker_id'] as String?,
        contractorId: j['contractor_id'] as String?,
        personName: j['person_name'] as String?,
        chowkTrade: j['chowk_trade'] as String?,
        chowkCount: _int(j['chowk_count']),
        note: j['note'] as String?,
      );

  final String projectId;
  final String projectName;
  final String? workerId;
  final String? contractorId;
  final String? personName;
  final String? chowkTrade;
  final int? chowkCount;
  final String? note;

  Map<String, Object?> toEntry() => {
        if (workerId != null) 'worker_id': workerId,
        if (contractorId != null) 'contractor_id': contractorId,
        if (chowkTrade != null) 'chowk_trade': chowkTrade,
        if (chowkCount != null) 'chowk_count': chowkCount,
        if (note != null) 'note': note,
      };
}

class PlanConflict {
  const PlanConflict({this.workerId, this.contractorId, required this.name, required this.projectNames});

  factory PlanConflict.fromJson(Map<String, dynamic> j) => PlanConflict(
        workerId: j['worker_id'] as String?,
        contractorId: j['contractor_id'] as String?,
        name: j['name'] as String? ?? '',
        projectNames: [for (final p in (j['project_names'] as List? ?? const [])) p as String],
      );

  final String? workerId;
  final String? contractorId;
  final String name;
  final List<String> projectNames;
}

/// Counts for the Home alert card.
class LabourAlerts {
  const LabourAlerts({required this.offSiteToday, required this.missedPunchOuts, required this.doubleBookingsTomorrow});

  final int offSiteToday;
  final int missedPunchOuts;
  final int doubleBookingsTomorrow;

  bool get isEmpty => offSiteToday == 0 && missedPunchOuts == 0 && doubleBookingsTomorrow == 0;
}
