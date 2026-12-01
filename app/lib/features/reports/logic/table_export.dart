import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/import/xlsx.dart';
import '../models/report.dart';

const _swap = {'₹': 'Rs.', '–': '-', '—': '-', '‘': "'", '’': "'", '“': '"', '”': '"', '…': '...'};

/// Text the built-in Helvetica can draw: `₹` becomes `Rs.` (Stage 3 ruling), dashes and quotes go plain,
/// and anything else outside Latin-1 becomes `?`.
String pdfSafe(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    b.write(_swap[c] ?? (r < 256 ? c : '?'));
  }
  return b.toString();
}

/// A report table as an A4 landscape PDF; the header repeats on every page.
Future<Uint8List> tablePdf(ReportTable t, String firmName) {
  final doc = pw.Document(title: t.title);
  final right = <int, pw.Alignment>{
    for (var i = 0; i < t.columns.length; i++)
      if (t.rows.isNotEmpty && t.rows.every((r) => i < r.length && (r[i].isEmpty || r[i].startsWith('₹'))) &&
          t.rows.any((r) => r[i].startsWith('₹')))
        i: pw.Alignment.centerRight,
  };
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(28),
    build: (_) => [
      pw.Text(pdfSafe(firmName), style: pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
      pw.SizedBox(height: 4),
      pw.Text(pdfSafe(t.title), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
      if (t.subtitle.isNotEmpty) pw.Text(pdfSafe(t.subtitle), style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 10),
      pw.TableHelper.fromTextArray(
        headers: [for (final c in t.columns) pdfSafe(c)],
        data: [
          for (final r in t.rows) [for (final c in r) pdfSafe(c)],
          if (t.totals != null) [for (final c in t.totals!) pdfSafe(c)],
        ],
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 9),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellAlignments: right,
        headerAlignments: right,
      ),
    ],
  ));
  return doc.save();
}

/// The same table as one sheet: header, rows, then the totals row when there is one.
Uint8List tableXlsx(ReportTable t) {
  final name = t.title.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ').trim();
  return writeXlsx(name.isEmpty ? 'Report' : (name.length > 31 ? name.substring(0, 31) : name), [
    t.columns,
    ...t.rows,
    if (t.totals != null) t.totals!,
  ]);
}
