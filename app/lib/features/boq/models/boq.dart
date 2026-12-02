double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
int? _i(Object? v) => (v as num?)?.toInt();

/// A BOQ line with its contract, measured and billed quantities. Money fields are null without money rights.
class BoqLine {
  const BoqLine({
    required this.id,
    required this.item,
    required this.unit,
    required this.qty,
    required this.changeQty,
    required this.contractQty,
    required this.measuredQty,
    required this.billedQty,
    required this.billableQty,
    required this.pct,
    this.code,
    this.category,
    this.description,
    this.room,
    this.activityId,
    this.ratePaise,
    this.contractPaise,
    this.donePaise,
    this.billedPaise,
  });

  final String id;
  final String? code;
  final String item;
  final String? category;
  final String? description;
  final String? room;
  final String unit;
  final double qty;
  final double changeQty;
  final double contractQty;
  final double measuredQty;
  final double billedQty;
  final double billableQty;
  final int pct;
  final String? activityId;
  final int? ratePaise;
  final int? contractPaise;
  final int? donePaise;
  final int? billedPaise;

  String get label => [?code, item].join(' ');

  factory BoqLine.fromJson(Map<String, dynamic> j) => BoqLine(
        id: j['id'] as String,
        code: j['code'] as String?,
        item: j['item'] as String,
        category: j['category'] as String?,
        description: j['description'] as String?,
        room: j['room'] as String?,
        unit: j['unit'] as String? ?? '',
        qty: _d(j['qty']),
        changeQty: _d(j['change_qty']),
        contractQty: _d(j['contract_qty']),
        measuredQty: _d(j['measured_qty']),
        billedQty: _d(j['billed_qty']),
        billableQty: _d(j['billable_qty']),
        pct: _i(j['pct']) ?? 0,
        activityId: j['activity_id'] as String?,
        ratePaise: _i(j['rate_paise']),
        contractPaise: _i(j['contract_paise']),
        donePaise: _i(j['done_paise']),
        billedPaise: _i(j['billed_paise']),
      );
}

class BoqSummary {
  const BoqSummary({required this.lines, this.contractPaise, this.donePaise, this.billedPaise});

  final List<BoqLine> lines;
  final int? contractPaise;
  final int? donePaise;
  final int? billedPaise;

  bool get hasMoney => contractPaise != null;

  factory BoqSummary.fromJson(Map<String, dynamic> j) {
    final t = j['totals'] as Map<String, dynamic>?;
    return BoqSummary(
      lines: [for (final l in (j['lines'] as List?) ?? const []) BoqLine.fromJson(l as Map<String, dynamic>)],
      contractPaise: _i(t?['contract_paise']),
      donePaise: _i(t?['done_paise']),
      billedPaise: _i(t?['billed_paise']),
    );
  }
}

class MbEntry {
  const MbEntry({required this.id, required this.measuredOn, required this.qty, this.note, this.byName, this.measuredBy});

  final String id;
  final DateTime measuredOn;
  final double qty;
  final String? note;
  final String? byName;
  final String? measuredBy;

  factory MbEntry.fromJson(Map<String, dynamic> j) => MbEntry(
        id: j['id'] as String,
        measuredOn: DateTime.parse(j['measured_on'] as String),
        qty: _d(j['qty']),
        note: j['note'] as String?,
        byName: j['by_name'] as String?,
        measuredBy: j['measured_by'] as String?,
      );
}

class BoqImportResult {
  const BoqImportResult({required this.inserted, required this.invalid, required this.mismatched});

  final int inserted;
  final List<int> invalid;
  final List<int> mismatched;

  factory BoqImportResult.fromJson(Map<String, dynamic> j) => BoqImportResult(
        inserted: _i(j['inserted']) ?? 0,
        invalid: [for (final i in (j['invalid'] as List?) ?? const []) (i as num).toInt()],
        mismatched: [for (final m in (j['mismatched'] as List?) ?? const []) ((m as Map)['row'] as num).toInt()],
      );
}
