import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/import/xlsx.dart';
import 'package:ipmapp/features/boq/models/boq.dart';
import 'package:ipmapp/features/tally/logic/day_book.dart';
import 'package:ipmapp/features/tally/logic/tally_xml.dart';
import 'package:ipmapp/features/tally/models/tally.dart';

import '../../helpers/fake_boq_repository.dart';
import '../../helpers/fake_tally_repository.dart';

final _tally = TallyData.fromJson({
  'company': 'Mehta Interiors LLP',
  'vouchers': [
    {
      'source_table': 'purchase_bills', 'source_id': 'b1', 'date': '2026-12-01', 'number': 'A-17', 'narration': 'Bill A-17',
      'entries': [
        {'ledger': 'Material', 'group': 'Purchase Accounts', 'amount_paise': 1180000},
        {'ledger': 'R&D "A"', 'group': 'Sundry Creditors', 'amount_paise': -1180000},
      ],
    },
  ],
  'ledgers': [
    {'name': 'Material', 'group': 'Purchase Accounts'},
    {'name': 'R&D "A"', 'group': 'Sundry Creditors'},
  ],
  'unmapped': [
    {'kind': 'vendor', 'source_id': 'v1', 'name': 'R&D "A"'},
  ],
});

void main() {
  test('BoqSummary without money keeps quantities', () {
    final s = BoqSummary.fromJson({
      'lines': [
        {'id': 'l1', 'code': 'K1', 'item': 'Kitchen shutters', 'unit': 'sqm', 'qty': 12, 'change_qty': 3, 'contract_qty': 15,
          'measured_qty': 12, 'billed_qty': 8, 'billable_qty': 4, 'pct': 80, 'rate_paise': null, 'contract_paise': null,
          'done_paise': null, 'billed_paise': null},
      ],
      'totals': {'contract_paise': null, 'done_paise': null, 'billed_paise': null},
    });
    final l = s.lines.single;
    expect(l.contractQty, 15);
    expect(l.billableQty, 4);
    expect(l.ratePaise, isNull);
    expect(s.contractPaise, isNull);
    expect(s.hasMoney, isFalse);
  });

  test('Tally XML: masters then vouchers, signed amounts, escaping', () {
    final xml = tallyXml(_tally, TallyVoucherType.purchase);
    expect(xml, contains('<SVCURRENTCOMPANY>Mehta Interiors LLP</SVCURRENTCOMPANY>'));
    expect(xml, contains('<VOUCHER VCHTYPE="Purchase" ACTION="Create">'));
    expect(xml, contains('<DATE>20261201</DATE>'));
    expect(xml, contains('<LEDGERNAME>Material</LEDGERNAME>\n<ISDEEMEDPOSITIVE>Yes</ISDEEMEDPOSITIVE>\n<AMOUNT>-11800.00</AMOUNT>'));
    expect(xml, contains('<ISDEEMEDPOSITIVE>No</ISDEEMEDPOSITIVE>\n<AMOUNT>11800.00</AMOUNT>'));
    expect(xml, contains('R&amp;D &quot;A&quot;'));
    expect(xml, contains('<PARENT>Sundry Creditors</PARENT>'));
    expect(xml.indexOf('<LEDGER NAME='), lessThan(xml.indexOf('<VOUCHER ')));
  });

  test('day book reads back with debit and credit columns', () {
    final rows = readXlsx(dayBookXlsx(_tally, 'Day book')).single.rows;
    expect(rows.first, ['Date', 'Type', 'Number', 'Ledger', 'Debit', 'Credit']);
    expect(rows[1], ['2026-12-01', 'Purchase', 'A-17', 'Material', '11800', '']);
    expect(rows[2], ['2026-12-01', 'Purchase', 'A-17', 'R&D "A"', '', '11800']);
  });

  test('voucher types map from the database', () {
    expect(TallyVoucherType.fromDb('journal'), TallyVoucherType.journal);
    expect(TallyVoucherType.payment.tallyName, 'Payment');
    expect(_tally.unmapped.single.name, 'R&D "A"');
  });

  test('the fakes record calls', () async {
    final b = FakeBoqRepository();
    await b.deleteMbEntry('e1');
    expect(b.last('deleteMbEntry'), ['e1']);
    final t = FakeTallyRepository();
    await t.setTallyLedger('f1', 'vendor', 'v1', 'X');
    expect(t.last('setTallyLedger'), ['f1', 'vendor', 'v1', 'X']);
    expect(utf8.encode(tallyXml(_tally, TallyVoucherType.purchase)), isNotEmpty);
  });
}
