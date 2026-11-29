import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/import/xlsx.dart';
import 'package:ipmapp/features/ffe/logic/ffe_export.dart';
import 'package:ipmapp/features/ffe/models/ffe_item.dart';
import 'package:ipmapp/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_ffe_repository.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  final items = [
    fakeFfe('f1', 'Sofa 3-seater', budgetRatePaise: 4500000, status: FfeStatus.approved),
    fakeFfe('f2', 'Wardrobe shutters', room: 'Master Bedroom', supplyMode: FfeSupplyMode.inHouse, qty: 2),
  ];

  test('ffeToXlsx writes the schedule columns', () {
    final sheet = readXlsx(ffeToXlsx(l10n, items)).single;
    expect(sheet.name, 'FF&E');
    expect(sheet.rows.first, [
      'Room', 'Item', 'Category', 'Size', 'Material', 'Finish', 'Colour/Shade', 'Brand', 'Model', 'Qty', 'Unit',
      'Supply', 'Vendor', 'Budget rate', 'Actual rate', 'Status',
    ]);
    final sofa = sheet.rows[1];
    expect(sofa[0], 'Living');
    expect(sofa[1], 'Sofa 3-seater');
    expect(sofa[9], '1');
    expect(sofa[11], 'Bought');
    expect(sofa[13], '45000');
    expect(sofa[15], 'Approved');
    expect(sheet.rows[2][11], 'Made in-house');
  });

  test('ffeToPdf makes a PDF', () async {
    final bytes = await ffeToPdf(l10n, 'Sharma Residence', items);
    expect(ascii.decode(bytes.sublist(0, 4)), '%PDF');
    final room = await ffeToPdf(l10n, 'Sharma Residence', items, room: 'Living');
    expect(room.length, greaterThan(100));
  });

  test('import rows are normalised for the server', () {
    expect(ffeImportRow({'room': 'Living', 'name': 'Rug', 'category': 'Soft furnishing', 'supply_mode': 'Client', 'budget_rate': '1,200'}), {
      'room': 'Living',
      'name': 'Rug',
      'category': 'soft_furnishing',
      'supply_mode': 'client_supplied',
      'budget_rate_paise': 120000,
    });
    expect(ffeImportRow({'room': 'Kitchen', 'name': 'Shutters', 'supply_mode': 'in house', 'qty': '4'})['supply_mode'], 'in_house');
  });
}
