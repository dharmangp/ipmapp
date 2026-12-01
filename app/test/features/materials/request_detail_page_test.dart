import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/request.dart';
import 'package:ipmapp/features/materials/ui/request_detail_page.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

class _Pickers extends Pickers {
  @override
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async =>
      [PickedFile(name: 'proof.jpg', bytes: Uint8List.fromList([1]), mime: 'image/jpeg')];
}

Future<FakeMaterialsRepository> pumpDetail(WidgetTester tester, MaterialRequest request,
    {FakeMaterialsRepository? repo}) async {
  repo ??= FakeMaterialsRepository();
  repo.details[request.id] = request;
  await pumpRouted(tester,
      initial: '/materials/requests/${request.id}',
      routes: [
        GoRoute(path: '/materials/requests/:id', builder: (_, s) => RequestDetailPage(requestId: s.pathParameters['id']!)),
        stubRoute('/materials/requests/:id/edit'),
      ],
      overrides: [
        ...signedInOverrides(permissions: const {'approvals.approve', 'materials.buy'}),
        materialsRepositoryProvider.overrideWithValue(repo),
        pickersProvider.overrideWithValue(_Pickers()),
      ]);
  return repo;
}

void main() {
  testWidgets('approve with the TMT rate marked wrong', (tester) async {
    final repo = await pumpDetail(tester, fakeRequest(can: const RequestRights(approve: true)));
    expect(find.text('Pending Approval'), findsWidgets);
    await tester.tap(find.byKey(const Key('request.approve')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rate.l2.wrong')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('approve.confirm')));
    await tester.pumpAndSettle();
    expect(repo.last('approveRequest'), ['r1', {'l2': 'wrong'}]);
  });

  testWidgets('no approve button without the right', (tester) async {
    await pumpDetail(tester, fakeRequest());
    expect(find.byKey(const Key('request.approve')), findsNothing);
  });

  testWidgets('part delivery records quantities and offers the balance draft', (tester) async {
    final repo = FakeMaterialsRepository()
      ..deliveryBalanceId = 'r2'
      ..details['r2'] = fakeRequest(id: 'r2', number: 43, status: RequestStatus.draft);
    await pumpDetail(tester, fakeRequest(status: RequestStatus.pickedUp, can: const RequestRights(deliver: true)), repo: repo);
    await tester.tap(find.byKey(const Key('request.deliver')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('deliver.confirm'))).onPressed, isNull); // photo first
    await tester.enterText(find.byKey(const Key('deliver.qty.l1')), '30');
    await tester.tap(find.byKey(const Key('deliver.unavailable.l2')));
    await tester.tap(find.byKey(const Key('deliver.photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('deliver.confirm')));
    await tester.pumpAndSettle();
    expect(repo.last('recordDelivery'), [
      'r1',
      {
        'l1': {'delivered_qty': 30, 'unavailable': false},
        'l2': {'delivered_qty': 0, 'unavailable': true},
      },
    ]);
    expect(repo.last('uploadRequestFile'), ['f1', 'r1', 'proof.jpg', RequestFileKind.deliveryPhoto]);
    expect(find.text('Balance of 2 lines saved as a new draft MR-0043'), findsOneWidget);
  });

  testWidgets('no bill needs no photo', (tester) async {
    final repo = await pumpDetail(
        tester, fakeRequest(status: RequestStatus.deliveredBillPending, can: const RequestRights(bill: true)));
    await tester.tap(find.byKey(const Key('request.bill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bill.none')));
    await tester.tap(find.byKey(const Key('pay.credit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bill.confirm')));
    await tester.pumpAndSettle();
    expect(repo.last('recordBill'), ['r1', BillType.none, PaymentMode.credit]);
    expect(repo.count('uploadRequestFile'), 0);
  });

  testWidgets('a request that moved on says so', (tester) async {
    final repo = FakeMaterialsRepository()..throwOn['verifyRequest'] = const PostgrestException(message: 'invalid_state');
    await pumpDetail(tester, fakeRequest(status: RequestStatus.deliveredBillUploaded, can: const RequestRights(verify: true)),
        repo: repo);
    await tester.tap(find.byKey(const Key('request.verify')));
    await tester.pumpAndSettle();
    expect(find.text('This request has moved on. Refresh and try again.'), findsOneWidget);
  });

  testWidgets('a wrong rate is flagged on the line', (tester) async {
    await pumpDetail(
        tester,
        fakeRequest(status: RequestStatus.approved, lines: [
          fakeLine('l1', fakeCement, 50, 42000, rateStatus: LineRateStatus.approved),
          fakeLine('l2', fakeTmt, 200, 6800, rateStatus: LineRateStatus.wrong),
        ]));
    expect(find.text('Rate marked wrong'), findsOneWidget);
  });
}
