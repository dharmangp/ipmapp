import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/import/xlsx.dart';
import 'package:ipmapp/features/accounts/logic/amount_words.dart';
import 'package:ipmapp/features/accounts/logic/gst.dart';
import 'package:ipmapp/features/accounts/logic/invoice_pdf.dart';
import 'package:ipmapp/features/accounts/logic/ledger_export.dart';
import 'package:ipmapp/features/accounts/models/accounts.dart';
import 'package:ipmapp/l10n/app_localizations_en.dart';

import '../../helpers/fake_accounts_repository.dart';

void main() {
  final l10n = AppLocalizationsEn();

  group('computeInvoice', () {
    test('odd paise, intra-state: CGST = SGST, round-off to the rupee', () {
      final m = computeInvoice([(qty: 3, ratePaise: 33333, gstRate: 18)], intraState: true);
      expect(m.taxable, 99999);
      expect(m.cgst, 9000);
      expect(m.sgst, 9000);
      expect(m.igst, 0);
      expect(m.roundOff, 1);
      expect(m.total, 118000);
    });

    test('inter-state: IGST only', () {
      final m = computeInvoice([(qty: 1, ratePaise: 10000000, gstRate: 18)], intraState: false);
      expect(m.igst, 1800000);
      expect(m.cgst, 0);
      expect(m.total, 11800000);
    });

    test('fractional qty and a quarter-percent rate', () {
      final m = computeInvoice([(qty: 2.5, ratePaise: 10001, gstRate: 0.25)], intraState: false);
      expect(m.lines.single.taxable, 25003);
      expect(m.igst, 63);
      expect(m.total, 25100);
      expect(m.roundOff, 34);
    });
  });

  group('amountInWords', () {
    test('lakhs', () => expect(amountInWords(11800000), 'Rupees One Lakh Eighteen Thousand Only'));
    test('paise', () => expect(amountInWords(123456789),
        'Rupees Twelve Lakh Thirty Four Thousand Five Hundred Sixty Seven and Eighty Nine Paise Only'));
    test('zero', () => expect(amountInWords(0), 'Rupees Zero Only'));
    test('crore', () => expect(amountInWords(1000000000), 'Rupees One Crore Only'));
  });

  test('ledger Excel reads back with a running balance', () {
    final rows = [
      LedgerRow(onDate: DateTime(2026, 11, 1), description: 'Opening balance'),
      LedgerRow(onDate: DateTime(2026, 11, 10), ref: 'A-17', description: 'Bill', creditPaise: 1522200),
      LedgerRow(onDate: DateTime(2026, 11, 15), ref: 'upi UTR1', description: 'Payment', debitPaise: 1000000),
    ];
    final sheet = readXlsx(ledgerXlsx(l10n, 'Shree Traders', rows)).single;
    expect(sheet.rows.first, [l10n.ledgerColDate, l10n.ledgerColRef, l10n.ledgerColDescription, l10n.ledgerColDebit,
      l10n.ledgerColCredit, l10n.ledgerColBalance]);
    expect(sheet.rows.last.last, '-5222');
    expect(runningBalance(rows).last, -522200);
  });

  test('invoice PDFs are valid for intra and inter state', () async {
    for (final intra in [true, false]) {
      final inv = Invoice(
        kind: InvoiceKind.taxInvoice,
        status: InvoiceStatus.issued,
        number: 'INV/2026-27/0001',
        issueDate: DateTime(2026, 11, 20),
        clientName: 'Mr Sharma',
        placeOfSupply: intra ? '27' : '29',
        intraState: intra,
        taxablePaise: 10000000,
        cgstPaise: intra ? 900000 : 0,
        sgstPaise: intra ? 900000 : 0,
        igstPaise: intra ? 0 : 1800000,
        totalPaise: 11800000,
        firm: const InvoiceFirm(name: 'Mehta Interiors LLP', gstin: '27AAPFU0939F1ZV', stateCode: '27'),
        lines: const [InvoiceLine(description: 'Interior works', hsnSac: '995411', qty: 1, ratePaise: 10000000,
            taxablePaise: 10000000, taxPaise: 1800000)],
      );
      final bytes = await invoicePdf(l10n, inv, null);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    }
  });

  test('Invoice.fromJson reads the get_invoice shape', () {
    final inv = Invoice.fromJson({
      'id': 'i1', 'kind': 'credit_note', 'status': 'draft', 'client_name': 'Mr Sharma', 'place_of_supply': '27',
      'intra_state': true, 'total_paise': 1180000, 'original_number': 'INV/2026-27/0001',
      'firm': {'name': 'Mehta', 'state_code': '27'},
      'lines': [{'description': 'Discount', 'qty': 1, 'rate_paise': 1000000, 'gst_rate': 18}],
      'line_refs': [{'variation_id': 'v1', 'milestone_id': null}],
    });
    expect(inv.kind, InvoiceKind.creditNote);
    expect(inv.lines.single.variationId, 'v1');
    expect(inv.firm.stateCode, '27');
    expect(inv.originalNumber, 'INV/2026-27/0001');
  });

  test('fake repository records calls by method name', () async {
    final repo = FakeAccountsRepository();
    await repo.decideExpense('e1', true, null);
    await repo.uploadExpensePhoto('f', 'e1', 0, Uint8List(1));
    expect(repo.count('decideExpense'), 1);
    expect(repo.last('uploadExpensePhoto'), ['f', 'e1', 0]);
  });
}
