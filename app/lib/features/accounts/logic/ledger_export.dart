import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/import/xlsx.dart';
import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../models/accounts.dart';

String _inr(int paise) => formatInr(paise).replaceAll('₹', 'Rs. ');

String _rupees(int paise) => paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

List<String> _header(AppLocalizations l10n) => [
      l10n.ledgerColDate, l10n.ledgerColRef, l10n.ledgerColDescription, l10n.ledgerColDebit, l10n.ledgerColCredit,
      l10n.ledgerColBalance,
    ];

/// A ledger as a PDF table with a running balance (debit-positive).
Future<Uint8List> ledgerExportPdf(AppLocalizations l10n, String title, List<LedgerRow> rows) {
  final doc = pw.Document(title: title);
  final date = DateFormat('d MMM y');
  final balance = runningBalance(rows);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    build: (_) => [
      pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 10),
      pw.TableHelper.fromTextArray(
        headers: _header(l10n),
        data: [
          for (final (i, r) in rows.indexed)
            [
              date.format(r.onDate), r.ref ?? '', r.description, r.debitPaise == 0 ? '' : _inr(r.debitPaise),
              r.creditPaise == 0 ? '' : _inr(r.creditPaise), _inr(balance[i]),
            ],
        ],
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellAlignments: {3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight, 5: pw.Alignment.centerRight},
      ),
    ],
  ));
  return doc.save();
}

/// The same ledger as one sheet, amounts in rupees.
Uint8List ledgerXlsx(AppLocalizations l10n, String title, List<LedgerRow> rows) {
  final balance = runningBalance(rows);
  final sheet = title.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ');
  return writeXlsx(sheet.length > 31 ? sheet.substring(0, 31) : sheet, [
    _header(l10n),
    for (final (i, r) in rows.indexed)
      [
        dbDay(r.onDate), r.ref ?? '', r.description, r.debitPaise == 0 ? '' : _rupees(r.debitPaise),
        r.creditPaise == 0 ? '' : _rupees(r.creditPaise), _rupees(balance[i]),
      ],
  ]);
}
