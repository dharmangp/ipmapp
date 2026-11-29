import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/import/xlsx.dart';
import '../../../core/money/money.dart';
import '../../../core/money/quantity.dart';
import '../../../l10n/app_localizations.dart';
import '../models/ffe_item.dart';
import '../ui/ffe_labels.dart';

List<String> _header(AppLocalizations l10n) => [
      l10n.ffeColRoom, l10n.ffeColItem, l10n.ffeColCategory, l10n.ffeColSize, l10n.ffeColMaterial, l10n.ffeColFinish,
      l10n.ffeColColour, l10n.ffeColBrand, l10n.ffeColModel, l10n.ffeColQty, l10n.ffeColUnit, l10n.ffeColSupply,
      l10n.ffeColVendor, l10n.ffeColBudgetRate, l10n.ffeColActualRate, l10n.ffeColStatus,
    ];

String _rupees(int? paise) => paise == null ? '' : (paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2));

String _plainQty(num q) => formatQty(q, '').trim().replaceAll(',', '');

/// The schedule as one "FF&E" sheet, rates in rupees.
Uint8List ffeToXlsx(AppLocalizations l10n, List<FfeItem> items) => writeXlsx('FF&E', [
      _header(l10n),
      for (final f in items)
        [
          f.room, f.name, ffeCategoryLabel(l10n, f.category), f.size ?? '', f.material ?? '', f.finish ?? '',
          f.colourCode ?? '', f.brand ?? '', f.model ?? '', _plainQty(f.qty), f.unit, ffeSupplyLabel(l10n, f.supplyMode),
          f.vendorName ?? '', _rupees(f.budgetRatePaise), _rupees(f.actualRatePaise), ffeStatusLabel(l10n, f.status),
        ],
    ]);

/// The built-in PDF fonts have no rupee glyph, so amounts are written "Rs. 45,000".
String _pdfInr(int paise) => formatInr(paise).replaceAll('₹', 'Rs. ');

/// A4 landscape schedule grouped by room, with budget totals per room and overall. [room] limits it to one room.
Future<Uint8List> ffeToPdf(AppLocalizations l10n, String projectName, List<FfeItem> items, {String? room}) async {
  final shown = [for (final f in items) if (room == null || f.room == room) f];
  final rooms = <String, List<FfeItem>>{};
  for (final f in shown) {
    rooms.putIfAbsent(f.room, () => []).add(f);
  }
  final total = shown.fold<int>(0, (s, f) => s + f.budgetTotalPaise);
  final doc = pw.Document(title: '$projectName – FF&E');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(24),
    header: (_) => pw.Text(
      room == null ? l10n.ffePdfTitle(projectName) : l10n.ffePdfTitleRoom(projectName, room),
      style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
    ),
    footer: (ctx) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8)),
    ),
    build: (_) => [
      for (final e in rooms.entries) ...[
        pw.SizedBox(height: 12),
        pw.Text('${e.key} · ${l10n.ffeBudgetShort(_pdfInr(e.value.fold(0, (s, f) => s + f.budgetTotalPaise)))}',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 8),
          headers: [
            l10n.ffeColItem, l10n.ffeColCategory, l10n.ffeColSpec, l10n.ffeColQty, l10n.ffeColSupply, l10n.ffeColVendor,
            l10n.ffeColBudgetRate, l10n.ffeColBudgetTotal, l10n.ffeColStatus,
          ],
          data: [
            for (final f in e.value)
              [
                f.name, ffeCategoryLabel(l10n, f.category), f.specLine, formatQty(f.qty, f.unit), ffeSupplyLabel(l10n, f.supplyMode),
                f.vendorName ?? '', f.budgetRatePaise == null ? '' : _pdfInr(f.budgetRatePaise!), _pdfInr(f.budgetTotalPaise),
                ffeStatusLabel(l10n, f.status),
              ],
          ],
        ),
      ],
      pw.SizedBox(height: 16),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(l10n.ffeBudgetTotal(_pdfInr(total)), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
      ),
    ],
  ));
  return doc.save();
}

String _norm(String s) => s.trim().toLowerCase().replaceAll('&', 'and').replaceAll(RegExp(r'[\s\-/]+'), '_');

/// A mapped spreadsheet row in the shape `import_ffe_items` takes: words such as "Soft furnishing" or
/// "Client" become enum values, the budget rate in rupees becomes paise, and empty cells are left out.
Map<String, dynamic> ffeImportRow(Map<String, String> row) {
  final out = <String, dynamic>{};
  for (final e in row.entries) {
    final v = e.value.trim();
    if (v.isEmpty) continue;
    switch (e.key) {
      case 'category':
        final n = _norm(v);
        final match = FfeCategory.values
            .where((c) => c.db == n || '${c.db}s' == n || c.db == n.replaceAll(RegExp(r's$'), ''))
            .firstOrNull;
        if (match != null) out['category'] = match.db;
      case 'supply_mode':
        final n = v.toLowerCase();
        final mode = n.contains('house') || n.contains('carp')
            ? FfeSupplyMode.inHouse
            : n.contains('client')
                ? FfeSupplyMode.clientSupplied
                : (n.contains('buy') || n.contains('bought') || n.contains('purchase') ? FfeSupplyMode.bought : null);
        if (mode != null) out['supply_mode'] = mode.db;
      case 'budget_rate':
        final p = rupeesToPaise(v);
        if (p != null) out['budget_rate_paise'] = p;
      default:
        out[e.key] = v;
    }
  }
  return out;
}
