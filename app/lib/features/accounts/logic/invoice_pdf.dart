import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../models/accounts.dart';
import 'amount_words.dart';

/// The built-in PDF fonts have no rupee glyph (Stage 3 ruling), so amounts read "Rs. 1,700".
String _inr(int paise) => formatInr(paise).replaceAll('₹', 'Rs. ');

String _qty(double q) => q == q.roundToDouble() ? q.toStringAsFixed(0) : q.toString();

String _rate(double r) => r == r.roundToDouble() ? '${r.toStringAsFixed(0)}%' : '$r%';

String invoiceTitle(AppLocalizations l10n, InvoiceKind kind) => switch (kind) {
      InvoiceKind.taxInvoice => l10n.invTaxInvoice,
      InvoiceKind.proforma => l10n.invProforma,
      InvoiceKind.creditNote => l10n.invCreditNote,
    };

String stateLabel(String code) => indianStates[code] == null ? code : '${indianStates[code]} ($code)';

pw.Widget _firmBlock(InvoiceFirm firm, Uint8List? logo) => pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      if (logo != null) pw.Container(width: 56, height: 56, margin: const pw.EdgeInsets.only(right: 12), child: pw.Image(pw.MemoryImage(logo))),
      pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(firm.name, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          if (firm.address != null) pw.Text(firm.address!, style: const pw.TextStyle(fontSize: 9)),
          if (firm.gstin != null) pw.Text('GSTIN ${firm.gstin}', style: const pw.TextStyle(fontSize: 9)),
          if (firm.phone != null || firm.email != null)
            pw.Text([firm.phone, firm.email].whereType<String>().join(' · '), style: const pw.TextStyle(fontSize: 9)),
        ]),
      ),
    ]);

pw.Widget _totalRow(String label, String value, {bool bold = false}) => pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.end,
      children: [
        pw.SizedBox(width: 140, child: pw.Text(label, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : null))),
        pw.SizedBox(
          width: 100,
          child: pw.Text(value,
              textAlign: pw.TextAlign.right, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : null)),
        ),
      ],
    );

/// Tax invoice, proforma or credit note, with CGST/SGST or IGST, HSN/SAC, round-off, amount in words and bank details.
Future<Uint8List> invoicePdf(AppLocalizations l10n, Invoice inv, Uint8List? logoPng) {
  final doc = pw.Document(title: inv.number ?? invoiceTitle(l10n, inv.kind));
  final date = DateFormat('d MMM y');
  final firm = inv.firm;
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    build: (_) => [
      _firmBlock(firm, logoPng),
      pw.SizedBox(height: 12),
      pw.Text(invoiceTitle(l10n, inv.kind), style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(l10n.invBillTo, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            pw.Text(inv.clientName, style: const pw.TextStyle(fontSize: 10)),
            if (inv.clientAddress != null) pw.Text(inv.clientAddress!, style: const pw.TextStyle(fontSize: 9)),
            if (inv.clientGstin != null) pw.Text('${l10n.invGstin} ${inv.clientGstin}', style: const pw.TextStyle(fontSize: 9)),
            pw.Text('${l10n.invPlaceOfSupply}: ${stateLabel(inv.placeOfSupply)}', style: const pw.TextStyle(fontSize: 9)),
          ]),
        ),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          if (inv.number != null) pw.Text('${l10n.invNumber} ${inv.number}', style: const pw.TextStyle(fontSize: 10)),
          if (inv.issueDate != null) pw.Text('${l10n.invDate} ${date.format(inv.issueDate!)}', style: const pw.TextStyle(fontSize: 10)),
          if (inv.dueDate != null) pw.Text('${l10n.invDueDate} ${date.format(inv.dueDate!)}', style: const pw.TextStyle(fontSize: 10)),
          if (inv.originalNumber != null) pw.Text(l10n.invAgainst(inv.originalNumber!), style: const pw.TextStyle(fontSize: 10)),
        ]),
      ]),
      pw.SizedBox(height: 12),
      pw.TableHelper.fromTextArray(
        headers: ['#', l10n.invColItem, l10n.invColHsn, l10n.invColQty, l10n.invColRate, l10n.invColGst, l10n.invColAmount],
        data: [
          for (final (i, l) in inv.lines.indexed)
            ['${i + 1}', l.description, l.hsnSac ?? '', '${_qty(l.qty)} ${l.unit ?? ''}'.trim(), _inr(l.ratePaise), _rate(l.gstRate),
              _inr(l.taxablePaise)],
        ],
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellAlignments: {3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight, 5: pw.Alignment.centerRight, 6: pw.Alignment.centerRight},
      ),
      pw.SizedBox(height: 8),
      _totalRow(l10n.invTaxable, _inr(inv.taxablePaise)),
      if (inv.intraState) ...[
        _totalRow(l10n.invCgst, _inr(inv.cgstPaise)),
        _totalRow(l10n.invSgst, _inr(inv.sgstPaise)),
      ] else
        _totalRow(l10n.invIgst, _inr(inv.igstPaise)),
      if (inv.roundOffPaise != 0) _totalRow(l10n.invRoundOff, _inr(inv.roundOffPaise)),
      _totalRow(l10n.invTotal, _inr(inv.totalPaise), bold: true),
      pw.SizedBox(height: 6),
      pw.Text('${l10n.invAmountWords}: ${amountInWords(inv.totalPaise)}', style: const pw.TextStyle(fontSize: 9)),
      if (firm.bankAccount != null || firm.upiId != null) ...[
        pw.SizedBox(height: 10),
        pw.Text(l10n.invBankDetails, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
        pw.Text([firm.bankName, firm.bankAccount, firm.bankIfsc].whereType<String>().join(' · '), style: const pw.TextStyle(fontSize: 9)),
        if (firm.upiId != null) pw.Text('UPI ${firm.upiId}', style: const pw.TextStyle(fontSize: 9)),
      ],
      if (inv.notes != null) ...[pw.SizedBox(height: 8), pw.Text(inv.notes!, style: const pw.TextStyle(fontSize: 9))],
      if (firm.invoiceTerms != null) ...[
        pw.SizedBox(height: 8),
        pw.Text(l10n.invTerms, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
        pw.Text(firm.invoiceTerms!, style: const pw.TextStyle(fontSize: 8)),
      ],
    ],
  ));
  return doc.save();
}

/// A client receipt.
Future<Uint8List> receiptPdf(AppLocalizations l10n, Receipt r, InvoiceFirm firm, String clientName, Uint8List? logoPng) {
  final doc = pw.Document(title: r.number);
  final date = DateFormat('d MMM y');
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      _firmBlock(firm, logoPng),
      pw.SizedBox(height: 12),
      pw.Text(l10n.invReceipt, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      pw.Text('${l10n.invNumber} ${r.number} · ${l10n.invDate} ${date.format(r.receivedOn)}', style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 10),
      pw.Text(l10n.invReceivedFrom(clientName, _inr(r.amountPaise)), style: const pw.TextStyle(fontSize: 11)),
      pw.Text(amountInWords(r.amountPaise), style: const pw.TextStyle(fontSize: 9)),
      pw.Text([r.mode.db.toUpperCase(), r.reference].whereType<String>().join(' · '), style: const pw.TextStyle(fontSize: 9)),
      if (r.allocations.isNotEmpty) ...[
        pw.SizedBox(height: 8),
        for (final a in r.allocations) pw.Text('${a.invoiceNumber}: ${_inr(a.amountPaise)}', style: const pw.TextStyle(fontSize: 9)),
      ],
    ]),
  ));
  return doc.save();
}
