DateTime? _dateOrNull(Object? v) => v == null ? null : DateTime.parse(v as String);
DateTime? _tsOrNull(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
List<Map<String, dynamic>> _list(Object? v) => [for (final r in (v as List?) ?? const []) r as Map<String, dynamic>];

enum SignoffKind {
  snagList('snag_list'),
  handover('handover');

  const SignoffKind(this.db);

  final String db;
}

/// A project on the portal home.
class PortalProjectCard {
  const PortalProjectCard({
    required this.id,
    required this.firmId,
    required this.firmName,
    required this.name,
    required this.status,
    required this.pct,
    this.nextActivity,
    this.nextActivityStart,
    this.pendingApprovals = 0,
  });

  final String id;
  final String firmId;
  final String firmName;
  final String name;
  final String status;
  final int pct;
  final String? nextActivity;
  final DateTime? nextActivityStart;
  final int pendingApprovals;

  factory PortalProjectCard.fromJson(Map<String, dynamic> j) {
    final next = j['next_activity'] as Map<String, dynamic>?;
    return PortalProjectCard(
      id: j['id'] as String,
      firmId: j['firm_id'] as String,
      firmName: j['firm_name'] as String? ?? '',
      name: j['name'] as String,
      status: j['status'] as String? ?? '',
      pct: _int(j['pct']),
      nextActivity: next?['name'] as String?,
      nextActivityStart: _dateOrNull(next?['planned_start']),
      pendingApprovals: _int(j['pending_approvals']),
    );
  }
}

class PortalActivity {
  const PortalActivity({required this.name, required this.status, this.code, this.plannedStart, this.plannedEnd});

  final String? code;
  final String name;

  /// The `activity_status` db value.
  final String status;
  final DateTime? plannedStart;
  final DateTime? plannedEnd;

  factory PortalActivity.fromJson(Map<String, dynamic> j) => PortalActivity(
        code: j['code'] as String?,
        name: j['name'] as String? ?? '',
        status: j['status'] as String? ?? 'not_started',
        plannedStart: _dateOrNull(j['planned_start']),
        plannedEnd: _dateOrNull(j['planned_end']),
      );
}

class PortalPhase {
  const PortalPhase({required this.name, required this.pct, required this.activities});

  final String name;
  final int pct;
  final List<PortalActivity> activities;

  factory PortalPhase.fromJson(Map<String, dynamic> j) => PortalPhase(
        name: j['name'] as String? ?? '',
        pct: _int(j['pct']),
        activities: [for (final a in _list(j['activities'])) PortalActivity.fromJson(a)],
      );
}

class PortalPhoto {
  const PortalPhoto({required this.path, required this.createdAt, this.caption});

  final String path;
  final String? caption;
  final DateTime createdAt;

  factory PortalPhoto.fromJson(Map<String, dynamic> j) => PortalPhoto(
        path: j['path'] as String,
        caption: j['caption'] as String?,
        createdAt: _tsOrNull(j['created_at']) ?? DateTime.now(),
      );
}

class PortalInvoice {
  const PortalInvoice({
    required this.id,
    required this.kind,
    required this.totalPaise,
    required this.balancePaise,
    this.number,
    this.issueDate,
    this.publicToken,
  });

  final String id;
  final String? number;

  /// tax_invoice | credit_note | proforma.
  final String kind;
  final DateTime? issueDate;
  final int totalPaise;
  final int balancePaise;
  final String? publicToken;

  factory PortalInvoice.fromJson(Map<String, dynamic> j) => PortalInvoice(
        id: j['id'] as String,
        number: j['number'] as String?,
        kind: j['kind'] as String? ?? 'tax_invoice',
        issueDate: _dateOrNull(j['issue_date']),
        totalPaise: _int(j['total_paise']),
        balancePaise: _int(j['balance_paise']),
        publicToken: j['public_token'] as String?,
      );
}

class PortalReceipt {
  const PortalReceipt({required this.receivedOn, required this.amountPaise, required this.mode});

  final DateTime receivedOn;
  final int amountPaise;
  final String mode;

  factory PortalReceipt.fromJson(Map<String, dynamic> j) => PortalReceipt(
        receivedOn: DateTime.parse(j['received_on'] as String),
        amountPaise: _int(j['amount_paise']),
        mode: j['mode'] as String? ?? '',
      );
}

class PortalMoney {
  const PortalMoney({this.invoices = const [], this.receipts = const [], this.balanceDuePaise = 0});

  final List<PortalInvoice> invoices;
  final List<PortalReceipt> receipts;
  final int balanceDuePaise;

  factory PortalMoney.fromJson(Map<String, dynamic>? j) => PortalMoney(
        invoices: [for (final i in _list(j?['invoices'])) PortalInvoice.fromJson(i)],
        receipts: [for (final r in _list(j?['receipts'])) PortalReceipt.fromJson(r)],
        balanceDuePaise: _int(j?['balance_due_paise']),
      );
}

class PortalVariation {
  const PortalVariation({
    required this.id,
    required this.title,
    required this.amountPaise,
    required this.status,
    this.description,
    this.decidedVia,
    this.clientComment,
    this.decidedAt,
  });

  final String id;
  final String title;
  final String? description;
  final int amountPaise;

  /// draft | approved | rejected.
  final String status;
  final String? decidedVia;
  final String? clientComment;
  final DateTime? decidedAt;

  bool get awaitingClient => status == 'draft';

  factory PortalVariation.fromJson(Map<String, dynamic> j) => PortalVariation(
        id: j['id'] as String,
        title: j['title'] as String,
        description: j['description'] as String?,
        amountPaise: _int(j['amount_paise']),
        status: j['status'] as String? ?? 'draft',
        decidedVia: j['decided_via'] as String?,
        clientComment: j['client_comment'] as String?,
        decidedAt: _tsOrNull(j['decided_at']),
      );
}

class PortalSnag {
  const PortalSnag({required this.title, required this.status, this.room, this.dueDate});

  final String title;
  final String? room;

  /// open | closed.
  final String status;
  final DateTime? dueDate;

  factory PortalSnag.fromJson(Map<String, dynamic> j) => PortalSnag(
        title: j['title'] as String,
        room: j['room'] as String?,
        status: j['status'] as String? ?? 'open',
        dueDate: _dateOrNull(j['due_date']),
      );
}

class Signoff {
  const Signoff({required this.accepted, required this.at, this.comment, this.byName});

  final bool accepted;
  final String? comment;
  final DateTime at;
  final String? byName;

  static Signoff? fromJson(Map<String, dynamic>? j) => j == null
      ? null
      : Signoff(
          accepted: j['accepted'] as bool? ?? false,
          comment: j['comment'] as String?,
          at: _tsOrNull(j['at']) ?? DateTime.now(),
          byName: j['by_name'] as String?,
        );
}

class PortalApprovalRow {
  const PortalApprovalRow({
    required this.id,
    required this.title,
    required this.category,
    required this.status,
    required this.revision,
    this.room,
    this.dueDate,
  });

  final String id;
  final String title;
  final String? room;

  /// The `approval_category` / `approval_status` db values.
  final String category;
  final String status;
  final int revision;
  final DateTime? dueDate;

  factory PortalApprovalRow.fromJson(Map<String, dynamic> j) => PortalApprovalRow(
        id: j['id'] as String,
        title: j['title'] as String,
        room: j['room'] as String?,
        category: j['category'] as String? ?? 'other',
        status: j['status'] as String? ?? 'pending',
        revision: _int(j['revision']),
        dueDate: _dateOrNull(j['due_date']),
      );
}

class PortalComment {
  const PortalComment({required this.body, required this.createdAt, this.authorName, this.mine = false});

  final String? authorName;
  final String body;
  final DateTime createdAt;
  final bool mine;

  factory PortalComment.fromJson(Map<String, dynamic> j) => PortalComment(
        authorName: j['author_name'] as String?,
        body: j['body'] as String? ?? '',
        createdAt: _tsOrNull(j['created_at']) ?? DateTime.now(),
        mine: j['mine'] as bool? ?? false,
      );
}

/// Everything the portal shows for one project (`portal_project`).
class PortalProject {
  const PortalProject({
    required this.id,
    required this.name,
    required this.firmName,
    required this.status,
    required this.pct,
    required this.money,
    this.startDate,
    this.targetDate,
    this.phases = const [],
    this.upcoming = const [],
    this.photos = const [],
    this.reports = const [],
    this.variations = const [],
    this.snags = const [],
    this.snagSignoff,
    this.handoverSignoff,
    this.openSnags = 0,
    this.approvals = const [],
    this.comments = const [],
  });

  final String id;
  final String name;
  final String firmName;
  final String status;
  final int pct;
  final DateTime? startDate;
  final DateTime? targetDate;
  final List<PortalPhase> phases;
  final List<PortalActivity> upcoming;
  final List<PortalPhoto> photos;
  final List<({String id, DateTime date})> reports;
  final PortalMoney money;
  final List<PortalVariation> variations;
  final List<PortalSnag> snags;
  final Signoff? snagSignoff;
  final Signoff? handoverSignoff;
  final int openSnags;
  final List<PortalApprovalRow> approvals;
  final List<PortalComment> comments;

  factory PortalProject.fromJson(Map<String, dynamic> j) {
    final p = j['project'] as Map<String, dynamic>;
    final s = j['signoffs'] as Map<String, dynamic>?;
    return PortalProject(
      id: p['id'] as String,
      name: p['name'] as String,
      firmName: p['firm_name'] as String? ?? '',
      status: p['status'] as String? ?? '',
      pct: _int(p['pct']),
      startDate: _dateOrNull(p['start_date']),
      targetDate: _dateOrNull(p['target_date']),
      phases: [for (final x in _list(j['phases'])) PortalPhase.fromJson(x)],
      upcoming: [for (final x in _list(j['upcoming'])) PortalActivity.fromJson(x)],
      photos: [for (final x in _list(j['photos'])) PortalPhoto.fromJson(x)],
      reports: [for (final x in _list(j['reports'])) (id: x['id'] as String, date: DateTime.parse(x['date'] as String))],
      money: PortalMoney.fromJson(j['money'] as Map<String, dynamic>?),
      variations: [for (final x in _list(j['variations'])) PortalVariation.fromJson(x)],
      snags: [for (final x in _list(j['snags'])) PortalSnag.fromJson(x)],
      snagSignoff: Signoff.fromJson(s?['snag_list'] as Map<String, dynamic>?),
      handoverSignoff: Signoff.fromJson(s?['handover'] as Map<String, dynamic>?),
      openSnags: _int(j['open_snags']),
      approvals: [for (final x in _list(j['approvals'])) PortalApprovalRow.fromJson(x)],
      comments: [for (final x in _list(j['comments'])) PortalComment.fromJson(x)],
    );
  }
}
