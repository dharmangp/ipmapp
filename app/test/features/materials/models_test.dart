import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/materials/models/request.dart';
import 'package:ipmapp/features/materials/models/stock.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> sampleRequestJson() => {
      'id': 'r1',
      'firm_id': 'f1',
      'number': 42,
      'project_id': 'p1',
      'store_id': null,
      'project_name': 'Sharma Residence',
      'store_name': null,
      'kind': 'standard',
      'status': 'pending_approval',
      'urgency': 'turbo',
      'activity_id': null,
      'remarks': 'For the slab',
      'requested_by': 'u1',
      'requested_by_name': 'Ravi',
      'rider_id': null,
      'rider_name': null,
      'parent_request_id': null,
      'parent_number': null,
      'rejection_reason': null,
      'bill_type': null,
      'payment_mode': null,
      'created_at': '2026-12-02T10:00:00Z',
      'updated_at': '2026-12-02T10:00:00Z',
      'submitted_at': '2026-12-02T10:05:00Z',
      'approved_at': null,
      'delivered_at': null,
      'verified_at': null,
      'lines': [
        {
          'id': 'l1', 'position': 1, 'item_id': 'cem', 'item_name': 'Cement OPC 53', 'unit': 'bag', 'brand': null,
          'size': null, 'qty': 50, 'rate_paise': 42000, 'rate_status': 'pending', 'vendor_id': null,
          'vendor_name': null, 'issued_to': null, 'delivered_qty': null, 'unavailable': false, 'ffe_item_id': null,
        },
        {
          'id': 'l2', 'position': 2, 'item_id': 'tmt', 'item_name': 'TMT 12mm', 'unit': 'kg', 'brand': null,
          'size': null, 'qty': 200.5, 'rate_paise': 6800, 'rate_status': 'wrong', 'vendor_id': 'v1',
          'vendor_name': 'Shree Traders', 'issued_to': null, 'delivered_qty': null, 'unavailable': false,
          'ffe_item_id': null,
        },
      ],
      'files': [
        {'id': 'fl1', 'kind': 'photo', 'path': 'f1/materials/r1/a.jpg', 'name': 'a.jpg', 'mime': 'image/jpeg',
         'size_bytes': 10, 'created_at': '2026-12-02T10:01:00Z'},
      ],
      'can': {
        'edit': true, 'submit': false, 'approve': true, 'buy': false, 'pickup': false, 'deliver': false,
        'bill': false, 'verify': false, 'cancel': true,
      },
    };

void main() {
  test('MaterialRequest.fromJson reads lines, files and rights', () {
    final r = MaterialRequest.fromJson(sampleRequestJson());
    expect(r.number, 42);
    expect(r.displayNumber, 'MR-0042');
    expect(r.status, RequestStatus.pendingApproval);
    expect(r.urgency, RequestUrgency.turbo);
    expect(r.location, const StockLocation.project('p1'));
    expect(r.locationName, 'Sharma Residence');
    expect(r.lines, hasLength(2));
    expect(r.lines[1].rateStatus, LineRateStatus.wrong);
    expect(r.lines[1].qty, 200.5);
    expect(r.lines[1].vendorName, 'Shree Traders');
    expect(r.totalPaise, 50 * 42000 + (200.5 * 6800).round());
    expect(r.files.single.kind, RequestFileKind.photo);
    expect(r.can.approve, isTrue);
    expect(r.can.buy, isFalse);
  });

  test('status values match the database', () {
    expect(RequestStatus.deliveredBillPending.db, 'delivered_bill_pending');
    expect(RequestStatus.fromDb('waiting_delivery'), RequestStatus.waitingDelivery);
    expect(StockMoveKind.transferOut.db, 'transfer_out');
    expect(BillType.nonGst.db, 'non_gst');
  });

  test('summary reads list rows', () {
    final s = MaterialRequestSummary.fromJson({
      'id': 'r1', 'number': 7, 'status': 'approved', 'kind': 'photo', 'urgency': 'jet', 'project_id': null,
      'project_name': null, 'store_id': 's1', 'store_name': 'Main Store', 'requested_by_name': 'Asha', 'line_count': 3,
      'total_paise': 125000, 'created_at': '2026-12-02T10:00:00Z', 'updated_at': '2026-12-02T10:00:00Z', 'waiting_days': 0,
    });
    expect(s.displayNumber, 'MR-0007');
    expect(s.locationName, 'Main Store');
    expect(s.location, const StockLocation.store('s1'));
    expect(s.kind, RequestKind.photo);
  });

  test('a location serialises to the RPC shape and compares by value', () {
    expect(const StockLocation.project('p1').toJson(), {'project_id': 'p1'});
    expect(const StockLocation.store('s1').toJson(), {'store_id': 's1'});
    expect(const StockLocation.project('p1') == const StockLocation.project('p1'), isTrue);
    expect(const StockLocation.project('p1') == const StockLocation.store('p1'), isFalse);
  });

  test('line input serialises only what the RPC takes', () {
    expect(const LineInput(itemId: 'cem', qty: 50, ratePaise: 42000).toJson(),
        {'item_id': 'cem', 'qty': 50, 'rate_paise': 42000});
  });

  test('new error codes map', () {
    expect(appErrorFrom(const PostgrestException(message: 'insufficient_stock')), AppErrorCode.insufficientStock);
    expect(appErrorFrom(const PostgrestException(message: 'invalid_state')), AppErrorCode.invalidState);
  });

  test('stock rows parse numeric quantities', () {
    final l = StockLevel.fromJson({'item_id': 'c', 'name': 'Cement', 'unit': 'bag', 'qty': 15, 'min_qty': 30, 'low': true});
    expect(l.qty, 15);
    expect(l.minQty, 30);
    expect(l.low, isTrue);
    final t = TimelineEntry.fromJson({
      'at': '2026-12-02T10:00:00Z', 'kind': 'transfer_out', 'qty': -20, 'balance': 15, 'reason': null,
      'ref': 'TR-0002', 'by_name': 'Ravi',
    });
    expect(t.kind, StockMoveKind.transferOut);
    expect(t.qty, -20);
  });
}
