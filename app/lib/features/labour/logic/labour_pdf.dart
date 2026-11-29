import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../models/labour.dart';
import '../ui/labour_labels.dart';

/// The built-in PDF fonts have no rupee glyph (Stage 3 ruling), so amounts read "Rs. 1,700".
String _inr(int paise) => formatInr(paise).replaceAll('₹', 'Rs. ');

pw.Widget _title(String text) => pw.Text(text, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold));

pw.Widget _rows(List<(String, String)> rows) => pw.TableHelper.fromTextArray(
      data: [for (final r in rows) [r.$1, r.$2]],
      cellStyle: const pw.TextStyle(fontSize: 10),
      cellAlignments: {1: pw.Alignment.centerRight},
    );

Future<Uint8List> payslipPdf(AppLocalizations l10n, SalarySheet sheet, SalaryLine line, String firmName) {
  final doc = pw.Document(title: 'Payslip');
  final month = DateFormat('MMMM y').format(sheet.month);
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      _title(firmName),
      pw.Text(l10n.pdfPayslipTitle(line.workerName, month)),
      pw.SizedBox(height: 12),
      _rows([
        (l10n.salaryUnits, line.paidUnits.toStringAsFixed(1)),
        (l10n.salaryGross, _inr(line.grossPaise)),
        (l10n.salaryOt, _inr(line.otPaise)),
        (l10n.peopleAllowances, _inr(line.allowancesPaise)),
        (l10n.peopleDeductions, _inr(line.deductionsPaise)),
        (l10n.salaryAdvance, _inr(line.advanceRecoveredPaise)),
        (l10n.salaryPaidInMonth, _inr(line.paidInMonthPaise)),
        (l10n.salaryNet, _inr(line.netPaise)),
      ]),
    ]),
  ));
  return doc.save();
}

Future<Uint8List> monthlyLabourReportPdf(
    AppLocalizations l10n, String firmName, DateTime month, List<DaySummary> days, String personName) {
  final doc = pw.Document(title: 'Labour report');
  final fmt = DateFormat('d MMM');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    build: (_) => [
      _title(firmName),
      pw.Text(l10n.pdfReportTitle(personName, DateFormat('MMMM y').format(month))),
      pw.SizedBox(height: 12),
      _rows([for (final d in days) (fmt.format(d.date), dayTypeLabel(l10n, d.dayType))]),
    ],
  ));
  return doc.save();
}

Future<Uint8List> ledgerPdf(AppLocalizations l10n, String personName, List<Payment> payments, int earnedPaise) {
  final doc = pw.Document(title: 'Ledger');
  final fmt = DateFormat('d MMM y');
  final paid = payments
      .where((p) => p.status == PaymentStatus.confirmed || p.status == PaymentStatus.pendingVerification)
      .fold<int>(0, (s, p) => s + p.amountPaise);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    build: (_) => [
      _title(l10n.pdfLedgerTitle(personName)),
      pw.SizedBox(height: 12),
      _rows([
        for (final p in payments)
          ('${fmt.format(p.paidOn ?? p.createdAt)} · ${paymentStatusLabel(l10n, p.status)}', _inr(p.amountPaise)),
        (l10n.myEarned, _inr(earnedPaise)),
        (l10n.myPaid, _inr(paid)),
        (l10n.pdfBalance, _inr(earnedPaise - paid)),
      ]),
    ],
  ));
  return doc.save();
}
