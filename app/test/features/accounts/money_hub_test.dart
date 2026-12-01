import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/accounts/data/accounts_repository.dart';
import 'package:ipmapp/features/accounts/models/accounts.dart';
import 'package:ipmapp/features/accounts/ui/bill_sheet.dart';
import 'package:ipmapp/features/accounts/ui/expense_sheet.dart';
import 'package:ipmapp/features/accounts/ui/ledger_page.dart';
import 'package:ipmapp/features/accounts/ui/money_hub_page.dart';
import 'package:ipmapp/features/accounts/ui/purchases_tab.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/labour/data/labour_repository.dart';
import 'package:ipmapp/features/labour/models/labour.dart';
import 'package:ipmapp/features/labour/ui/people_tab.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_accounts_repository.dart';
import '../../helpers/fake_labour_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

class _Pickers extends Pickers {
  final saved = <String>[];

  @override
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async =>
      [PickedFile(name: 'slip.jpg', bytes: Uint8List(3), mime: 'image/jpeg')];

  @override
  Future<bool> saveFile(String fileName, Uint8List bytes, String mimeType) async {
    saved.add(fileName);
    return true;
  }
}

const _po = PurchaseOrder(
  id: 'po1', number: 1, status: PoStatus.received, vendorId: 'v1', vendorName: 'Shree Traders', projectId: 'p1',
  locationName: 'Sharma Residence', totalPaise: 1260000, grnNumber: 1,
  lines: [PoLine(id: 'pl1', itemName: 'Cement OPC 53', unit: 'bag', qty: 30, ratePaise: 42000, receivedQty: 30)],
);

FakeAccountsRepository _repo() {
  final repo = FakeAccountsRepository();
  repo.results['listExpenses'] = () async => <Expense>[
        Expense(id: 'e1', projectId: 'p1', projectName: 'Sharma Residence', costHeadId: 'h6', costHeadName: 'Site expenses',
            amountPaise: 60000, spentOn: DateTime(2026, 11, 30), description: 'Tea', status: ExpenseStatus.submitted,
            submittedByName: 'Sunil', pettyCash: true),
      ];
  repo.results['listCostHeads'] = () async => const [CostHead(id: 'h6', name: 'Site expenses'), CostHead(id: 'h1', name: 'Material', systemKey: 'material')];
  repo.results['listVendors'] = () async => const [VendorRow(id: 'v1', name: 'Shree Traders', creditDays: 30)];
  repo.results['pettyCashBalance'] = () async => 140000;
  repo.results['recordExpense'] = () async => 'e9';
  repo.results['vendorPaymentQueue'] = () async => <QueueRow>[
        QueueRow(billId: 'b1', vendorId: 'v1', vendorName: 'Shree Traders', billNo: 'A-17', billDate: DateTime(2026, 11, 10),
            dueDate: DateTime(2026, 12, 10), outstandingPaise: 522200),
      ];
  repo.results['missingGstBills'] = () async => const <MissingGstBill>[];
  repo.results['listPurchaseOrders'] = () async => const [_po];
  repo.results['getPurchaseOrder'] = () async => _po;
  repo.results['listVendorPayments'] = () async => const <VendorPayment>[];
  repo.results['vendorAgeing'] = () async => const [AgeingRow(vendorId: 'v1', vendorName: 'Shree Traders', d1to30: 522200, outstandingPaise: 522200)];
  repo.results['recordPurchaseBill'] = () async => 'b9';
  repo.results['ledger'] = () async => <LedgerRow>[
        LedgerRow(onDate: DateTime(2026, 4, 1), description: 'Opening balance'),
        LedgerRow(onDate: DateTime(2026, 11, 10), ref: 'A-17', description: 'Bill', creditPaise: 1522200),
        LedgerRow(onDate: DateTime(2026, 11, 15), ref: 'upi', description: 'Payment', debitPaise: 1000000),
      ];
  return repo;
}

Future<(FakeAccountsRepository, _Pickers, GoRouter)> _pump(WidgetTester tester, Widget page,
    {Set<String> permissions = const {'accounts.manage', 'money.view', 'approvals.approve', 'expenses.submit'},
    List<AppRole> roles = const [AppRole.accountant]}) async {
  final repo = _repo();
  final pickers = _Pickers();
  final router = await pumpRouted(tester,
      initial: '/t',
      routes: [
        GoRoute(path: '/t', builder: (_, _) => Scaffold(body: page)),
        stubRoute('/money'),
        stubRoute('/ledger/:kind/:id'),
      ],
      overrides: [
        ...signedInOverrides(roles: roles, permissions: permissions),
        accountsRepositoryProvider.overrideWithValue(repo),
        pickersProvider.overrideWithValue(pickers),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
      ]);
  return (repo, pickers, router);
}

void main() {
  testWidgets('a site engineer sees only Expenses', (tester) async {
    await _pump(tester, const MoneyHubPage(), permissions: const {'expenses.submit'}, roles: const [AppRole.siteEngineer]);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Purchases'), findsNothing);
    expect(find.text('Vendors'), findsNothing);
  });

  testWidgets('the accountant sees Expenses, Purchases and Vendors', (tester) async {
    await _pump(tester, const MoneyHubPage());
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Purchases'), findsOneWidget);
    expect(find.text('Vendors'), findsOneWidget);
  });

  testWidgets('a petty-cash slip needs a photo; photos upload before the expense, under its id', (tester) async {
    final (repo, _, _) = await _pump(tester, const ExpenseSheet(firmId: 'f1'));
    await tester.enterText(find.byKey(const Key('expense.amount')), '600');
    await tester.enterText(find.byKey(const Key('expense.desc')), 'Tea and snacks');
    await tester.tap(find.byKey(const Key('expense.petty')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('expense.save'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('expense.photos')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expense.save')));
    await tester.pumpAndSettle();
    expect(repo.order.where((n) => n == 'uploadExpensePhoto' || n == 'recordExpense'), ['uploadExpensePhoto', 'recordExpense']);
    final sent = repo.last('recordExpense').first as Map<String, dynamic>;
    expect(sent['id'], repo.last('uploadExpensePhoto')[1]);
    expect(sent['amount_paise'], 60000);
    expect(sent['petty_cash'], true);
    expect((sent['photo_paths'] as List).single, 'f1/expenses/${sent['id']}/0.jpg');
  });

  testWidgets('rejecting an expense needs a reason', (tester) async {
    final (repo, _, _) = await _pump(tester, const MoneyHubPage());
    await tester.tap(find.byKey(const Key('expense.reject.e1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('reject.confirm'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('reject.reason')), 'No slip');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reject.confirm')));
    await tester.pumpAndSettle();
    expect(repo.last('decideExpense'), ['e1', false, 'No slip']);
  });

  testWidgets('a bill from a PO flags a changed rate and sends the PO line', (tester) async {
    final (repo, _, _) = await _pump(tester, const BillSheet(firmId: 'f1', poId: 'po1'));
    expect(find.text('Rate differs from PO'), findsNothing);
    await tester.enterText(find.byKey(const Key('bill.no')), 'A-17');
    await tester.enterText(find.byKey(const Key('bill.rate.0')), '430');
    await tester.pumpAndSettle();
    expect(find.text('Rate differs from PO'), findsOneWidget);
    await tester.tap(find.byKey(const Key('bill.save')));
    await tester.pumpAndSettle();
    final sent = repo.last('recordPurchaseBill').first as Map<String, dynamic>;
    expect(sent['po_id'], 'po1');
    expect((sent['lines'] as List).single['po_line_id'], 'pl1');
    expect((sent['lines'] as List).single['rate_paise'], 43000);
  });

  testWidgets('a payment cannot allocate more than a bill owes', (tester) async {
    await _pump(tester, const PurchasesTab());
    await tester.tap(find.byKey(const Key('queue.pay.b1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('pay.save'))).onPressed, isNotNull);
    await tester.enterText(find.byKey(const Key('pay.alloc.b1')), '6000');
    await tester.enterText(find.byKey(const Key('pay.amount')), '6000');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('pay.save'))).onPressed, isNull);
  });

  testWidgets('the ledger page shows a running balance and saves Excel', (tester) async {
    final (_, pickers, _) = await _pump(tester, const LedgerPage(kind: 'vendor', id: 'v1', name: 'Shree Traders'));
    expect(find.text('−₹5,222'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ledger.xlsx')));
    await tester.pumpAndSettle();
    expect(pickers.saved.single, endsWith('.xlsx'));
  });

  testWidgets("the person sheet's Ledger opens the ledger page", (tester) async {
    final labour = FakeLabourRepository();
    labour.results['listPeople'] = () async => <Person>[
          const Worker(id: 'w1', name: 'Ramesh', payType: PayType.daily, dailyWagePaise: 70000, canViewPay: true),
        ];
    labour.results['personBalance'] = () async => const Balance(earned: 0, paid: 0, inProcess: 0, advance: 0);
    final router = await pumpRouted(tester,
        initial: '/t',
        routes: [GoRoute(path: '/t', builder: (_, _) => const Scaffold(body: PeopleTab())), stubRoute('/ledger/:kind/:id')],
        overrides: [
          ...signedInOverrides(roles: const [AppRole.accountant], permissions: const {'labour.manage', 'payroll.manage'}),
          labourRepositoryProvider.overrideWithValue(labour),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        ]);
    await tester.tap(find.text('Ramesh'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('person.ledger')));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/ledger/worker/w1');
  });
}
