import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/accounts/data/accounts_repository.dart';
import 'package:ipmapp/features/accounts/models/accounts.dart';
import 'package:ipmapp/features/accounts/ui/firm_profile_page.dart';
import 'package:ipmapp/features/accounts/ui/invoice_page.dart';
import 'package:ipmapp/features/accounts/ui/money_hub_page.dart';
import 'package:ipmapp/features/accounts/ui/project_money_tab.dart';
import 'package:ipmapp/features/accounts/ui/public_invoice_page.dart';
import 'package:ipmapp/features/accounts/ui/receipt_sheet.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/home/ui/home_page.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_accounts_repository.dart';
import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

const _firm = FirmProfile(id: 'f1', name: 'Mehta Interiors', gstin: '27AAPFU0939F1ZV', stateCode: '27', address: 'Andheri');

Invoice _issued() => const Invoice(
      id: 'i1', kind: InvoiceKind.taxInvoice, status: InvoiceStatus.issued, number: 'INV/2026-27/0001', clientName: 'Mr Sharma',
      placeOfSupply: '27', taxablePaise: 10000000, cgstPaise: 900000, sgstPaise: 900000, totalPaise: 11800000,
      balancePaise: 11800000, projectId: 'p1', publicToken: 'abcdef0123456789abcdef0123456789',
      firm: InvoiceFirm(name: 'Mehta Interiors', stateCode: '27'),
      lines: [InvoiceLine(description: 'Interior works', qty: 1, ratePaise: 10000000, taxablePaise: 10000000, taxPaise: 1800000)],
    );

FakeAccountsRepository _repo() {
  final repo = FakeAccountsRepository();
  repo.results['getFirmProfile'] = () async => _firm;
  repo.results['getInvoice'] = () async => _issued();
  repo.results['saveInvoiceDraft'] = () async => 'i2';
  repo.results['issueInvoice'] = () async => 'INV/2026-27/0002';
  repo.results['clientSummary'] = () async => const ClientSummary(
        contractPaise: 100000000, invoicedPaise: 47200000, receivedPaise: 20000000, balanceDuePaise: 27200000,
        milestones: [Milestone(id: 'm1', name: 'Advance 40%', amountPaise: 40000000, invoiceId: 'i1', invoiceNumber: 'INV/2026-27/0001')],
      );
  repo.results['approvedVariations'] = () async => <({String id, String title, int amountPaise})>[];
  repo.results['projectSpend'] = () async => const [
        BudgetLine(costHeadId: 'h6', name: 'Site expenses', budgetPaise: 500000, spentPaise: 600000, over: true),
        BudgetLine(costHeadId: 'h1', name: 'Material', systemKey: 'material', budgetPaise: 10000000, spentPaise: 1522200, committedPaise: 1360000),
      ];
  repo.results['listInvoices'] = () async => <InvoiceRow>[
        const InvoiceRow(id: 'i1', kind: InvoiceKind.taxInvoice, status: InvoiceStatus.issued, number: 'INV/2026-27/0001',
            projectId: 'p1', projectName: 'Sharma Residence', clientName: 'Mr Sharma', totalPaise: 47200000, balancePaise: 27200000),
      ];
  repo.results['listCostHeads'] = () async => const [CostHead(id: 'h6', name: 'Site expenses'), CostHead(id: 'h1', name: 'Material')];
  repo.results['moneyAlerts'] = () async => const MoneyAlerts(overBudget: 2);
  repo.results['publicInvoice'] = () async => null;
  repo.results['recordReceipt'] = () async => 'r1';
  return repo;
}

Future<(FakeAccountsRepository, GoRouter)> _pump(WidgetTester tester, Widget page,
    {Set<String> permissions = const {'accounts.manage', 'money.view', 'budgets.manage', 'firm.settings'}, Invoice? invoice}) async {
  final repo = _repo();
  if (invoice != null) repo.results['getInvoice'] = () async => invoice;
  final router = await pumpRouted(tester,
      initial: '/t',
      routes: [
        GoRoute(path: '/t', builder: (_, _) => Scaffold(body: page)),
        stubRoute('/money'),
        stubRoute('/money/invoice/:id'),
        stubRoute('/ledger/:kind/:id'),
      ],
      overrides: [
        ...signedInOverrides(roles: const [AppRole.admin], permissions: permissions),
        accountsRepositoryProvider.overrideWithValue(repo),
        materialsRepositoryProvider.overrideWithValue(FakeMaterialsRepository()),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
      ]);
  return (repo, router);
}

void main() {
  testWidgets('saving a running-bill draft keeps each BOQ link', (tester) async {
    final (repo, _) = await _pump(tester, const InvoicePage(invoiceId: 'i3', projectId: 'p1'),
        invoice: const Invoice(
          id: 'i3', kind: InvoiceKind.taxInvoice, status: InvoiceStatus.draft, clientName: 'Mr Sharma', placeOfSupply: '27',
          projectId: 'p1', firm: InvoiceFirm(name: 'Mehta Interiors', stateCode: '27'),
          lines: [InvoiceLine(description: 'K1 Shutters (BOQ)', qty: 8, unit: 'sqm', ratePaise: 420000, boqLineId: 'l1')],
        ));
    await tester.tap(find.byKey(const Key('inv.save')));
    await tester.pumpAndSettle();
    final payload = repo.last('saveInvoiceDraft').first as Map;
    expect(((payload['lines'] as List).single as Map)['boq_line_id'], 'l1');
  });

  testWidgets('the accountant sees all four money tabs', (tester) async {
    await _pump(tester, const MoneyHubPage());
    for (final t in ['Expenses', 'Purchases', 'Vendors', 'Invoices']) {
      expect(find.text(t), findsOneWidget);
    }
  });

  testWidgets('a draft shows CGST and SGST in the firm state, IGST elsewhere, and totals follow the qty', (tester) async {
    await _pump(tester, const InvoicePage(invoiceId: 'new', projectId: 'p1'));
    await tester.enterText(find.byKey(const Key('inv.desc.0')), 'Interior works');
    await tester.enterText(find.byKey(const Key('inv.rate.0')), '100000');
    await tester.pumpAndSettle();
    expect(find.text('CGST'), findsOneWidget);
    expect(find.text('SGST'), findsOneWidget);
    expect(find.text('₹1,18,000'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('inv.qty.0')), '2');
    await tester.pumpAndSettle();
    expect(find.text('₹2,36,000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('inv.pos')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Karnataka (29)').last);
    await tester.pumpAndSettle();
    expect(find.text('IGST'), findsOneWidget);
    expect(find.text('CGST'), findsNothing);
  });

  testWidgets('issue saves the draft, then issues after the confirmation', (tester) async {
    final (repo, _) = await _pump(tester, const InvoicePage(invoiceId: 'new', projectId: 'p1'));
    await tester.enterText(find.byKey(const Key('inv.desc.0')), 'Interior works');
    await tester.enterText(find.byKey(const Key('inv.rate.0')), '100000');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inv.issue')));
    await tester.pumpAndSettle();
    expect(repo.count('issueInvoice'), 0);
    await tester.tap(find.byKey(const Key('inv.issue.confirm')));
    await tester.pumpAndSettle();
    expect(repo.order.where((n) => n == 'saveInvoiceDraft' || n == 'issueInvoice'), ['saveInvoiceDraft', 'issueInvoice']);
    expect(repo.last('issueInvoice').first, 'i2');
  });

  testWidgets('an issued invoice is read-only and copies its public link', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    await _pump(tester, const InvoicePage(invoiceId: 'i1'));
    expect(find.byType(TextField), findsNothing);
    expect(find.text('INV/2026-27/0001'), findsWidgets);
    await tester.tap(find.byKey(const Key('inv.copyLink')));
    await tester.pumpAndSettle();
    expect(copied, contains('/#/i/abcdef0123456789abcdef0123456789'));
  });

  testWidgets('a dead public link says so, with no session', (tester) async {
    final repo = _repo();
    await pumpRouted(tester,
        initial: '/i/bad',
        routes: [GoRoute(path: '/i/:token', builder: (_, s) => PublicInvoicePage(token: s.pathParameters['token']!))],
        overrides: [accountsRepositoryProvider.overrideWithValue(repo)]);
    expect(find.text('This invoice link is no longer valid.'), findsOneWidget);
    expect(repo.last('publicInvoice'), ['bad']);
  });

  testWidgets('project Money tab marks the over-budget head and shows the balance due', (tester) async {
    await _pump(tester, ProjectMoneyTab(project: fakeDetail()));
    expect(find.byKey(const Key('budget.over.h6')), findsOneWidget);
    expect(find.byKey(const Key('budget.over.h1')), findsNothing);
    expect(find.text('Balance due ₹2,72,000'), findsOneWidget);
  });

  testWidgets('a receipt cannot allocate more than the invoice balance', (tester) async {
    await _pump(tester, const ReceiptSheet(projectId: 'p1'));
    await tester.enterText(find.byKey(const Key('receipt.amount')), '300000');
    await tester.enterText(find.byKey(const Key('receipt.alloc.i1')), '300000');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('receipt.save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('receipt.alloc.i1')), '200000');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('receipt.save'))).onPressed, isNotNull);
  });

  testWidgets('the Home money card shows non-zero counts only', (tester) async {
    await _pump(tester, const HomePage(), permissions: const {'money.view', 'accounts.manage'});
    expect(find.text('2 heads over budget'), findsOneWidget);
    expect(find.textContaining('expenses to approve'), findsNothing);
  });

  testWidgets('the firm profile saves the state and GSTIN', (tester) async {
    final (repo, _) = await _pump(tester, const FirmProfilePage());
    await tester.enterText(find.byKey(const Key('firm.gstin')), '29AAPFU0939F1ZV');
    await tester.tap(find.byKey(const Key('firm.state')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Karnataka (29)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('firm.save')));
    await tester.pumpAndSettle();
    final sent = repo.last('updateFirmProfile')[1] as Map<String, dynamic>;
    expect(sent['gstin'], '29AAPFU0939F1ZV');
    expect(sent['state_code'], '29');
  });
}
