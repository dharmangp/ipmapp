import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/features/ffe/models/ffe_item.dart';

void main() {
  test('FfeItem.fromJson reads category, supply mode, budget and links', () {
    final f = FfeItem.fromJson({
      'id': 'f1', 'project_id': 'p1', 'room': 'Living', 'name': 'Sofa 3-seater', 'category': 'soft_furnishing',
      'size': '2100 x 900', 'material': 'Teak', 'finish': 'Matte', 'colour_code': 'NCS S 2010-Y30R', 'brand': 'Urban Ladder',
      'model': 'Camden', 'qty': 1, 'unit': 'nos', 'image_path': null, 'supply_mode': 'client_supplied', 'vendor_id': null,
      'vendor_name': null, 'budget_rate_paise': 4500000, 'actual_rate_paise': null, 'status': 'awaiting_approval',
      'notes': null, 'position': 1, 'activity_ids': ['a14'], 'request_id': null, 'request_number': null,
    });
    expect(f.category, FfeCategory.softFurnishing);
    expect(f.supplyMode, FfeSupplyMode.clientSupplied);
    expect(f.status, FfeStatus.awaitingApproval);
    expect(f.budgetRatePaise, 4500000);
    expect(f.budgetTotalPaise, 4500000);
    expect(f.activityIds, ['a14']);
    expect(f.specLine, '2100 x 900 · Teak · Matte · NCS S 2010-Y30R · Urban Ladder Camden');
  });

  test('summary row', () {
    final s = FfeSummaryRow.fromJson({'room': 'Living', 'category': 'furniture', 'items': 2, 'budget_paise': 100, 'actual_paise': 0});
    expect(s.items, 2);
    expect(s.category, FfeCategory.furniture);
  });
}
