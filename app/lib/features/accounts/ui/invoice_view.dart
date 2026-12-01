import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../logic/amount_words.dart';
import '../logic/invoice_pdf.dart' show invoiceTitle, stateLabel;
import '../models/accounts.dart';
import 'money_labels.dart';

/// One label/amount line of an invoice's totals.
Widget totalLine(BuildContext context, String label, int paise, {bool bold = false}) {
  final style = bold ? Theme.of(context).textTheme.titleMedium : null;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(children: [Expanded(child: Text(label, style: style)), Text(formatInr(paise), style: style)]),
  );
}

/// The totals block: taxable, CGST + SGST or IGST, round-off, total.
Widget totalsBlock(BuildContext context,
    {required bool intraState, required int taxable, required int cgst, required int sgst, required int igst, required int roundOff,
    required int total}) {
  final l10n = AppLocalizations.of(context);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    totalLine(context, l10n.invTaxable, taxable),
    if (intraState) ...[
      totalLine(context, l10n.invCgst, cgst),
      totalLine(context, l10n.invSgst, sgst),
    ] else
      totalLine(context, l10n.invIgst, igst),
    if (roundOff != 0) totalLine(context, l10n.invRoundOff, roundOff),
    totalLine(context, l10n.invTotal, total, bold: true),
  ]);
}

/// Read-only invoice body, shared by the issued view and the public link.
class InvoiceView extends StatelessWidget {
  const InvoiceView({super.key, required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final i = invoice;
    final muted = Theme.of(context).textTheme.bodySmall;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(i.firm.name, style: Theme.of(context).textTheme.titleLarge),
      if (i.firm.address != null) Text(i.firm.address!, style: muted),
      if (i.firm.gstin != null) Text('${l10n.invGstin} ${i.firm.gstin}', style: muted),
      const SizedBox(height: 12),
      Text(invoiceTitle(l10n, i.kind), style: Theme.of(context).textTheme.titleMedium),
      if (i.number != null) Text(i.number!),
      if (i.issueDate != null) Text('${l10n.invDate} ${shortDate(context, i.issueDate!)}'),
      if (i.dueDate != null) Text('${l10n.invDueDate} ${shortDate(context, i.dueDate!)}'),
      if (i.originalNumber != null) Text(l10n.invAgainst(i.originalNumber!)),
      const SizedBox(height: 12),
      Text(l10n.invBillTo, style: Theme.of(context).textTheme.labelLarge),
      Text(i.clientName),
      if (i.clientAddress != null) Text(i.clientAddress!, style: muted),
      if (i.clientGstin != null) Text('${l10n.invGstin} ${i.clientGstin}', style: muted),
      Text('${l10n.invPlaceOfSupply}: ${stateLabel(i.placeOfSupply)}', style: muted),
      const Divider(height: 24),
      for (final l in i.lines)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.description),
          subtitle: Text([
            if (l.hsnSac != null) l.hsnSac!,
            '${l.qty == l.qty.roundToDouble() ? l.qty.toInt() : l.qty} ${l.unit ?? ''} × ${formatInr(l.ratePaise)}'.trim(),
            '${l10n.invColGst} ${l.gstRate == l.gstRate.roundToDouble() ? l.gstRate.toInt() : l.gstRate}%',
          ].join(' · ')),
          trailing: Text(formatInr(l.taxablePaise)),
        ),
      const Divider(height: 24),
      totalsBlock(context,
          intraState: i.intraState, taxable: i.taxablePaise, cgst: i.cgstPaise, sgst: i.sgstPaise, igst: i.igstPaise,
          roundOff: i.roundOffPaise, total: i.totalPaise),
      const SizedBox(height: 8),
      Text('${l10n.invAmountWords}: ${amountInWords(i.totalPaise)}', style: muted),
      if (i.firm.bankAccount != null || i.firm.upiId != null) ...[
        const SizedBox(height: 12),
        Text(l10n.invBankDetails, style: Theme.of(context).textTheme.labelLarge),
        Text([i.firm.bankName, i.firm.bankAccount, i.firm.bankIfsc].whereType<String>().join(' · '), style: muted),
        if (i.firm.upiId != null) Text('UPI ${i.firm.upiId}', style: muted),
      ],
      if (i.notes != null) ...[const SizedBox(height: 8), Text(i.notes!)],
      if (i.firm.invoiceTerms != null) ...[const SizedBox(height: 8), Text(i.firm.invoiceTerms!, style: muted)],
    ]);
  }
}
