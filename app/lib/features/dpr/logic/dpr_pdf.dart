import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../l10n/app_localizations.dart';
import '../../reports/logic/table_export.dart' show pdfSafe;
import '../models/dpr.dart';
import '../ui/dpr_labels.dart';

String _qty(double q) => q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);

pw.Widget _heading(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Text(pdfSafe(text), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
    );

pw.Widget _note(String label, String text) => text.trim().isEmpty
    ? pw.SizedBox()
    : pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4),
        child: pw.RichText(
            text: pw.TextSpan(style: const pw.TextStyle(fontSize: 10), children: [
          pw.TextSpan(text: '${pdfSafe(label)}: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.TextSpan(text: pdfSafe(text)),
        ])),
      );

pw.Widget _table(AppLocalizations l10n, List<String> headers, List<List<String>> rows) => rows.isEmpty
    ? pw.Text(pdfSafe(l10n.dprNothing), style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600))
    : pw.TableHelper.fromTextArray(
        headers: [for (final h in headers) pdfSafe(h)],
        data: [for (final r in rows) [for (final c in r) pdfSafe(c)]],
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellStyle: const pw.TextStyle(fontSize: 9),
      );

/// The DPR as an A4 PDF with the spec's six numbered sections, in order: manpower, work done, material received
/// and used, issues and hindrances, safety, tomorrow's plan.
Future<Uint8List> dprPdf(AppLocalizations l10n, Dpr d, String projectName, String firmName) {
  final s = d.sections;
  final doc = pw.Document(title: l10n.dprTitle);
  final day = DateFormat('EEE d MMM y').format(d.date);
  final f = d.fields;
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    build: (_) => [
      pw.Text(pdfSafe(firmName), style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
      pw.SizedBox(height: 4),
      pw.Text(pdfSafe('${l10n.dprTitle} · $projectName'), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
      pw.Text(pdfSafe(day), style: const pw.TextStyle(fontSize: 10)),
      if (d.submitted && d.submittedByName != null && d.submittedAt != null)
        pw.Text(pdfSafe(l10n.dprSubmittedBy(d.submittedByName!, DateFormat('d MMM y, h:mm a').format(d.submittedAt!))),
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700))
      else if (!d.submitted)
        pw.Text(pdfSafe(l10n.dprStatusDraft), style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      _note(l10n.dprWeather, f.weather),
      // 1. Manpower
      _heading('1. ${l10n.dprSectionManpower}'),
      pw.Text(pdfSafe(l10n.dprPlannedPresent(s.manpower.planned, s.manpower.present)), style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 4),
      _table(l10n, [l10n.dprColName, l10n.dprColPlanned, l10n.dprColAttendance], [
        for (final r in s.manpower.rows)
          [r.name, r.planned ? l10n.dprYes : '', r.dayType == null ? l10n.dprNotMarked : dayTypeText(l10n, r.dayType!)],
      ]),
      _note(l10n.dprManpowerNote, f.manpowerNote),
      // 2. Work done
      _heading('2. ${l10n.dprSectionWork}'),
      _table(l10n, [l10n.dprColActivity, l10n.dprColProgress, l10n.dprColNote, l10n.dprColBy, l10n.dprColPhotos], [
        for (final w in s.work)
          [
            [if (w.activityCode != null) w.activityCode!, w.activityName].join(' '),
            '${w.progressPct}%${w.status == null ? '' : ' · ${activityStatusText(l10n, w.status!)}'}',
            w.note ?? '',
            w.author ?? '',
            '${w.photoCount}',
          ],
      ]),
      _note(l10n.dprWorkDone, f.workDone),
      // 3. Material received and used
      _heading('3. ${l10n.dprSectionMaterial}'),
      _table(l10n, [l10n.dprColMovement, l10n.dprColItem, l10n.dprColQty, l10n.dprColNote], [
        for (final r in s.received)
          [l10n.dprReceived, r.item, '${_qty(r.qty)} ${r.unit}', r.requestNumber == null ? '' : '#${r.requestNumber}'],
        for (final r in s.used) [l10n.dprUsed, r.item, '${_qty(r.qty)} ${r.unit}', r.note ?? ''],
      ]),
      if (s.transport.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        _table(l10n, [l10n.dprColTransport, l10n.dprColStatus], [
          for (final t in s.transport) ['TM-${t.number.toString().padLeft(4, '0')} ${t.title}', t.status],
        ]),
      ],
      // 4. Issues and hindrances
      _heading('4. ${l10n.dprSectionIssues}'),
      _table(l10n, [l10n.dprColIssue, l10n.dprColStatus, l10n.dprColOwner], [
        for (final i in s.issues)
          [i.raisedToday ? '${i.title} (${l10n.dprNewToday})' : i.title, issueStatusText(l10n, i.status), i.owner ?? ''],
      ]),
      _note(l10n.dprHindrances, f.hindrances),
      // 5. Safety
      _heading('5. ${l10n.dprSectionSafety}'),
      pw.Text(pdfSafe(f.safety.trim().isEmpty ? l10n.dprNothing : f.safety), style: const pw.TextStyle(fontSize: 10)),
      // 6. Tomorrow's plan
      _heading('6. ${l10n.dprSectionTomorrow}'),
      _table(l10n, [l10n.dprColName, l10n.dprColKind], [
        for (final p in s.tomorrow) [p.name, planKindText(l10n, p.kind)],
      ]),
      _note(l10n.dprTomorrowNote, f.tomorrowNote),
    ],
  ));
  return doc.save();
}
