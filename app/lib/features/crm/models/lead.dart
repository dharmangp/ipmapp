DateTime? _dateOrNull(Object? v) => v == null ? null : DateTime.parse(v as String);
DateTime? _tsOrNull(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

enum LeadStage {
  newLead('new'),
  contacted('contacted'),
  siteVisit('site_visit'),
  designPresented('design_presented'),
  quotationSent('quotation_sent'),
  negotiation('negotiation'),
  won('won'),
  lost('lost');

  const LeadStage(this.db);

  final String db;

  static LeadStage fromDb(String v) => values.firstWhere((s) => s.db == v, orElse: () => newLead);

  /// The open stages, in order, for the stepper.
  static const flow = [newLead, contacted, siteVisit, designPresented, quotationSent, negotiation];

  bool get isClosed => this == won || this == lost;
}

enum CallOutcome {
  connected('connected'),
  noAnswer('no_answer'),
  busy('busy'),
  callback('callback'),
  notInterested('not_interested'),
  wrongNumber('wrong_number');

  const CallOutcome(this.db);

  final String db;

  static CallOutcome fromDb(String v) => values.firstWhere((o) => o.db == v, orElse: () => connected);
}

class LeadCall {
  const LeadCall({required this.outcome, required this.at, this.note, this.byName});

  final CallOutcome outcome;
  final DateTime at;
  final String? note;
  final String? byName;

  factory LeadCall.fromJson(Map<String, dynamic> j) => LeadCall(
        outcome: CallOutcome.fromDb(j['outcome'] as String),
        at: DateTime.parse((j['at'] ?? j['created_at']) as String).toLocal(),
        note: j['note'] as String?,
        byName: j['by_name'] as String?,
      );
}

class Lead {
  const Lead({
    required this.id,
    required this.firmId,
    required this.name,
    required this.stage,
    required this.createdAt,
    this.phone,
    this.email,
    this.source,
    this.projectType,
    this.areaSqft,
    this.budgetPaise,
    this.location,
    this.tags = const [],
    this.ownerId,
    this.ownerName,
    this.nextFollowUp,
    this.followUpNote,
    this.lostReason,
    this.projectId,
    this.calls = 0,
    this.lastCall,
  });

  final String id;
  final String firmId;
  final String name;
  final String? phone;
  final String? email;
  final String? source;

  /// The `project_type` db value (residential, commercial, …).
  final String? projectType;
  final double? areaSqft;
  final int? budgetPaise;
  final String? location;
  final List<String> tags;
  final LeadStage stage;
  final String? ownerId;
  final String? ownerName;
  final DateTime? nextFollowUp;
  final String? followUpNote;
  final String? lostReason;
  final String? projectId;
  final DateTime createdAt;
  final int calls;
  final LeadCall? lastCall;

  bool overdueOn(DateTime today) =>
      !stage.isClosed && nextFollowUp != null && nextFollowUp!.isBefore(DateTime(today.year, today.month, today.day));

  factory Lead.fromJson(Map<String, dynamic> j) => Lead(
        id: j['id'] as String,
        firmId: j['firm_id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        source: j['source'] as String?,
        projectType: j['project_type'] as String?,
        areaSqft: (j['area_sqft'] as num?)?.toDouble(),
        budgetPaise: (j['budget_paise'] as num?)?.toInt(),
        location: j['location'] as String?,
        tags: [for (final t in (j['tags'] as List?) ?? const []) t as String],
        stage: LeadStage.fromDb(j['stage'] as String? ?? 'new'),
        ownerId: j['owner_id'] as String?,
        ownerName: j['owner_name'] as String?,
        nextFollowUp: _dateOrNull(j['next_follow_up']),
        followUpNote: j['follow_up_note'] as String?,
        lostReason: j['lost_reason'] as String?,
        projectId: j['project_id'] as String?,
        createdAt: _tsOrNull(j['created_at']) ?? DateTime.now(),
        calls: (j['calls'] as num?)?.toInt() ?? 0,
        lastCall: j['last_call'] == null ? null : LeadCall.fromJson(j['last_call'] as Map<String, dynamic>),
      );
}

class MessageTemplate {
  const MessageTemplate({required this.id, required this.name, required this.body});

  final String id;
  final String name;
  final String body;

  factory MessageTemplate.fromJson(Map<String, dynamic> j) =>
      MessageTemplate(id: j['id'] as String, name: j['name'] as String, body: j['body'] as String);
}

class ImportResult {
  const ImportResult({required this.inserted, required this.duplicates, required this.invalid});

  final int inserted;
  final List<({int row, String phone})> duplicates;
  final List<int> invalid;

  factory ImportResult.fromJson(Map<String, dynamic> j) => ImportResult(
        inserted: (j['inserted'] as num?)?.toInt() ?? 0,
        duplicates: [
          for (final d in (j['duplicates'] as List?) ?? const [])
            (row: ((d as Map)['row'] as num).toInt(), phone: d['phone'] as String? ?? ''),
        ],
        invalid: [for (final i in (j['invalid'] as List?) ?? const []) (i as num).toInt()],
      );
}
