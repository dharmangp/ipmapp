import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/accounts/data/accounts_repository.dart';
import 'package:ipmapp/features/accounts/models/accounts.dart';
import 'package:ipmapp/features/accounts/ui/bill_sheet.dart';
import 'package:ipmapp/features/accounts/ui/project_money_tab.dart';
import 'package:ipmapp/features/accounts/ui/purchases_tab.dart';
import 'package:ipmapp/features/accounts/ui/vendor_sheet.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_accounts_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

FakeAccountsRepository _repo() {
  final repo = FakeAccountsRepository();
  repo.results['getVendor'] = () async => const VendorDetail(id: 'v1', name: 'Shree Traders', creditDays: 30);
  repo.results['getVendorBank'] = () async => null;
  repo.results['vendorFiles'] = () async => <({String name, String path})>[];
  repo.results['settleVendor'] = () async => 's1';
  repo.results['listCostHeads'] = () async => const [CostHead(id: 'h1', name: 'Material', systemKey: 'material')];
  repo.results['listVendors'] = () async => const <VendorRow>[];
  repo.results['getPurchaseOrder'] = () async => const PurchaseOrder(
        id: 'po1', number: 1, status: PoStatus.received, vendorId: 'v1', vendorName: 'Shree Traders', projectId: 'p1',
        lines: [
          PoLine(id: 'pl1', itemName: 'Cement', qty: 50, ratePaise: 42000, receivedQty: 30),
          PoLine(id: 'pl2', itemName: 'Tiles', qty: 10, ratePaise: 50000, receivedQty: 0),
        ],
      );
  repo.results['vendorPaymentQueue'] = () async => <QueueRow>[
        QueueRow(billId: 'b1', vendorId: 'v1', vendorName: 'Shree Traders', billNo: 'A-17', billDate: DateTime(2026, 11, 10),
            dueDate: DateTime(2026, 12, 10), outstandingPaise: 522200),
      ];
  repo.results['missingGstBills'] = () async => const <MissingGstBill>[];
  repo.results['listPurchaseOrders'] = () async => const <PurchaseOrder>[];
  repo.results['listVendorPayments'] = () async => <VendorPayment>[
        VendorPayment(id: 'pay1', vendorId: 'v1', vendorName: 'Shree Traders', status: PaymentStatus.confirmed, amountPaise: 500000,
            unallocatedPaise: 500000, createdAt: DateTime(2026, 11, 1)),
      ];
  repo.results['projectSpend'] = () async => const <BudgetLine>[];
  repo.results['clientSummary'] = () async => ClientSummary(receipts: [
        Receipt(id: 'rc1', number: 'RC/2026-27/0001', receivedOn: DateTime(2026, 11, 25), amountPaise: 1000000, mode: PayMode.bank,
            unallocatedPaise: 1000000),
      ]);
  repo.results['listInvoices'] = () async => const <InvoiceRow>[
        InvoiceRow(id: 'i1', kind: InvoiceKind.taxInvoice, status: InvoiceStatus.issued, number: 'INV/2026-27/0001', projectId: 'p1',
            projectName: 'Sharma Residence', clientName: 'Mr Sharma', totalPaise: 1180000, balancePaise: 680000),
      ];
  return repo;
}

Future<FakeAccountsRepository> _pump(WidgetTester tester, Widget page) async {
  final repo = _repo();
  await pumpRouted(tester,
      initial: '/t',
      routes: [GoRoute(path: '/t', builder: (_, _) => Scaffold(body: page)), stubRoute('/ledger/:kind/:id')],
      overrides: [
        ...signedInOverrides(roles: const [AppRole.accountant], permissions: const {'accounts.manage', 'money.view', 'materials.buy'}),
        accountsRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
      ]);
  return repo;
}

void main() {
  testWidgets('settling a vendor asks for the date and a confirmation', (tester) async {
    final repo = await _pump(tester, const VendorSheet(firmId: 'f1', vendorId: 'v1'));
    await tester.tap(find.byKey(const Key('vendor.settle')));
    await tester.pumpAndSettle();
    expect(repo.count('settleVendor'), 0);
    await tester.tap(find.byKey(const Key('settle.confirm')));
    await tester.pumpAndSettle();
    final upTo = repo.last('settleVendor')[1] as DateTime;
    final yesterday = DateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 1));
    expect(upTo, yesterday);
  });

  testWidgets('a bill from a PO skips lines where nothing arrived', (tester) async {
    await _pump(tester, const BillSheet(firmId: 'f1', poId: 'po1'));
    expect(find.byKey(const Key('bill.rate.0')), findsOneWidget);
    expect(find.byKey(const Key('bill.rate.1')), findsNothing);
    await tester.enterText(find.byKey(const Key('bill.no')), 'A-17');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('bill.save'))).onPressed, isNotNull);
  });

  testWidgets('a vendor advance can be applied to an open bill', (tester) async {
    final repo = await _pump(tester, const PurchasesTab());
    await tester.tap(find.byKey(const Key('vpay.apply.pay1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apply.save')));
    await tester.pumpAndSettle();
    expect(repo.last('allocateVendorAdvance'), ['pay1', {'b1': 500000}]);
  });

  testWidgets('an unallocated receipt can be applied to an invoice', (tester) async {
    final repo = await _pump(tester, ProjectMoneyTab(project: fakeDetail()));
    await tester.tap(find.byKey(const Key('receipt.apply.rc1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apply.save')));
    await tester.pumpAndSettle();
    expect(repo.last('allocateReceipt'), ['rc1', {'i1': 680000}]);
  });
}
