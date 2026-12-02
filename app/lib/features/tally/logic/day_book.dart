import 'dart:typed_data';

import '../../../core/import/xlsx.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../models/tally.dart';

String _rupees(int paise) => '${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}';

/// The vouchers as a day book: one row per ledger entry, debit and credit in rupees.
Uint8List dayBookXlsx(TallyData d, String title) {
  final rows = <List<String>>[
    ['Date', 'Type', 'Number', 'Ledger', 'Debit', 'Credit'],
  ];
  for (final v in d.vouchers) {
    final t = _typeFor(v.sourceTable);
    for (final e in v.entries) {
      rows.add([
        dbDay(v.date),
        t.tallyName,
        v.number,
        e.ledger,
        e.amountPaise > 0 ? _rupees(e.amountPaise) : '',
        e.amountPaise < 0 ? _rupees(-e.amountPaise) : '',
      ]);
    }
  }
  final name = title.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ');
  return writeXlsx(name.length > 31 ? name.substring(0, 31) : name, rows);
}

TallyVoucherType _typeFor(String table) => switch (table) {
      'sales_invoices' => TallyVoucherType.sales,
      'purchase_bills' => TallyVoucherType.purchase,
      'payments' || 'expenses' => TallyVoucherType.payment,
      'client_receipts' => TallyVoucherType.receipt,
      _ => TallyVoucherType.journal,
    };
