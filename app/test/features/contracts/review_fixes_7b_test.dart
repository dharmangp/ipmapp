import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/features/boq/ui/boq_import_page.dart';
import 'package:ipmapp/features/tally/logic/tally_xml.dart';
import 'package:ipmapp/features/tally/models/tally.dart';

void main() {
  test('a credit note is exported as a Credit Note voucher', () {
    final d = TallyData.fromJson({
      'company': 'Mehta',
      'vouchers': [
        {'source_table': 'sales_invoices', 'source_id': 'c1', 'date': '2026-11-20', 'number': 'CN/1', 'vch_type': 'Credit Note',
          'entries': [
            {'ledger': 'Sales', 'group': 'Sales Accounts', 'amount_paise': 100},
            {'ledger': 'Client', 'group': 'Sundry Debtors', 'amount_paise': -100},
          ]},
        {'source_table': 'sales_invoices', 'source_id': 'i1', 'date': '2026-11-15', 'number': 'INV/1', 'entries': []},
      ],
      'ledgers': [],
      'unmapped': [],
    });
    final xml = tallyXml(d, TallyVoucherType.sales);
    expect(xml, contains('<VOUCHER VCHTYPE="Credit Note" ACTION="Create">'));
    expect(xml, contains('<VOUCHER VCHTYPE="Sales" ACTION="Create">'));
  });

  test('BOQ cells parse as numbers and money rounds to paise', () {
    expect(boqPaise('5561.4225'), 556142);
    expect(boqPaise('1,18,000'), 11800000);
    expect(boqPaise('333.3333333333'), 33333);
    expect(boqPaise('abc'), isNull);
    expect(boqNumber('1.25'), 1.25);
    expect(boqNumber('12'), 12);
    expect(boqNumber('twelve'), isNull);
  });
}
