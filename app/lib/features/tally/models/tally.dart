enum TallyVoucherType {
  sales('sales', 'Sales'),
  purchase('purchase', 'Purchase'),
  payment('payment', 'Payment'),
  receipt('receipt', 'Receipt'),
  journal('journal', 'Journal');

  const TallyVoucherType(this.db, this.tallyName);

  final String db;

  /// The VCHTYPE name in TallyPrime.
  final String tallyName;

  static TallyVoucherType fromDb(String v) => values.firstWhere((t) => t.db == v, orElse: () => journal);
}

/// One ledger line: amount > 0 is a debit, < 0 a credit.
class TallyEntry {
  const TallyEntry({required this.ledger, required this.group, required this.amountPaise});

  final String ledger;
  final String group;
  final int amountPaise;

  factory TallyEntry.fromJson(Map<String, dynamic> j) => TallyEntry(
        ledger: j['ledger'] as String,
        group: j['group'] as String? ?? '',
        amountPaise: (j['amount_paise'] as num).toInt(),
      );
}

class TallyVoucher {
  const TallyVoucher({
    required this.sourceTable,
    required this.sourceId,
    required this.date,
    required this.number,
    required this.entries,
    this.narration,
    this.vchType,
  });

  final String sourceTable;
  final String sourceId;
  final DateTime date;
  final String number;
  final String? narration;
  final List<TallyEntry> entries;

  /// The Tally voucher type when it differs from the export's (a credit note in a Sales export).
  final String? vchType;

  /// The total of the debit side.
  int get amountPaise => entries.where((e) => e.amountPaise > 0).fold(0, (s, e) => s + e.amountPaise);

  factory TallyVoucher.fromJson(Map<String, dynamic> j) => TallyVoucher(
        sourceTable: j['source_table'] as String,
        sourceId: j['source_id'] as String,
        date: DateTime.parse(j['date'] as String),
        number: j['number'] as String? ?? '',
        narration: j['narration'] as String?,
        vchType: j['vch_type'] as String?,
        entries: [for (final e in (j['entries'] as List?) ?? const []) TallyEntry.fromJson(e as Map<String, dynamic>)],
      );
}

class TallyUnmapped {
  const TallyUnmapped({required this.kind, required this.name, this.sourceId});

  final String kind;
  final String? sourceId;
  final String name;

  factory TallyUnmapped.fromJson(Map<String, dynamic> j) =>
      TallyUnmapped(kind: j['kind'] as String, sourceId: j['source_id'] as String?, name: j['name'] as String);
}

/// `tally_vouchers`: the company, its vouchers, the ledgers they use, and ledgers still on their default names.
class TallyData {
  const TallyData({required this.company, required this.vouchers, required this.ledgers, required this.unmapped});

  final String company;
  final List<TallyVoucher> vouchers;
  final List<({String name, String group})> ledgers;
  final List<TallyUnmapped> unmapped;

  factory TallyData.fromJson(Map<String, dynamic> j) => TallyData(
        company: j['company'] as String? ?? '',
        vouchers: [for (final v in (j['vouchers'] as List?) ?? const []) TallyVoucher.fromJson(v as Map<String, dynamic>)],
        ledgers: [
          for (final l in (j['ledgers'] as List?) ?? const [])
            (name: (l as Map)['name'] as String, group: l['group'] as String? ?? ''),
        ],
        unmapped: [for (final u in (j['unmapped'] as List?) ?? const []) TallyUnmapped.fromJson(u as Map<String, dynamic>)],
      );
}

/// A ledger source with its default and (optional) mapped Tally name.
class TallyLedger {
  const TallyLedger({required this.kind, required this.defaultName, required this.group, this.sourceId, this.ledgerName});

  final String kind;
  final String? sourceId;
  final String defaultName;
  final String group;
  final String? ledgerName;

  factory TallyLedger.fromJson(Map<String, dynamic> j) => TallyLedger(
        kind: j['kind'] as String,
        sourceId: j['source_id'] as String?,
        defaultName: j['default_name'] as String? ?? '',
        group: j['group'] as String? ?? '',
        ledgerName: j['ledger_name'] as String?,
      );
}

class TallyExportLog {
  const TallyExportLog({
    required this.id,
    required this.type,
    required this.from,
    required this.to,
    required this.count,
    required this.at,
    this.byName,
  });

  final String id;
  final TallyVoucherType type;
  final DateTime from;
  final DateTime to;
  final int count;
  final DateTime at;
  final String? byName;

  factory TallyExportLog.fromJson(Map<String, dynamic> j) => TallyExportLog(
        id: j['id'] as String,
        type: TallyVoucherType.fromDb(j['voucher_type'] as String),
        from: DateTime.parse(j['from_date'] as String),
        to: DateTime.parse(j['to_date'] as String),
        count: (j['item_count'] as num?)?.toInt() ?? 0,
        at: DateTime.parse(j['created_at'] as String).toLocal(),
        byName: j['by_name'] as String?,
      );
}
