import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/labour/data/labour_repository.dart';
import 'package:ipmapp/features/labour/models/labour.dart';
import 'package:ipmapp/features/labour/ui/payments_tab.dart';
import 'package:ipmapp/features/labour/ui/people_tab.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_labour_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Future<FakeLabourRepository> pumpTab(WidgetTester tester, Widget tab, {List<Payment> payments = const []}) async {
  final repo = FakeLabourRepository();
  repo.results['listPeople'] = () async => <Person>[
        const Worker(id: 'w1', name: 'Ramesh', payType: PayType.daily, dailyWagePaise: 70000, canViewPay: true),
      ];
  repo.results['personBalance'] = () async => const Balance(earned: 335000, paid: 0, inProcess: 0, advance: 0);
  repo.results['listPayments'] = () async => payments;
  repo.results['addChowkEntry'] = () async => 'ch1';
  await pumpRouted(tester,
      initial: '/t',
      routes: [GoRoute(path: '/t', builder: (_, _) => Scaffold(body: tab))],
      overrides: [
        ...signedInOverrides(roles: const [AppRole.accountant], permissions: const {'labour.manage', 'payroll.manage'}),
        labourRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
      ]);
  return repo;
}

void main() {
  testWidgets('a monthly worker needs a salary', (tester) async {
    await pumpTab(tester, const PeopleTab());
    await tester.tap(find.byKey(const Key('people.addWorker')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('worker.name')), 'Sunita');
    await tester.tap(find.byKey(const Key('worker.pay.monthly')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('worker.save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('worker.wage')), '30000');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('worker.save'))).onPressed, isNotNull);
  });

  testWidgets('an advance over the limit is explained', (tester) async {
    final repo = await pumpTab(tester, const PeopleTab());
    repo.failNext['recordPayment'] = const AppException(AppErrorCode.advanceLimit);
    await tester.tap(find.text('Ramesh'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('person.pay')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pay.amount')), '5000');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pay.save')));
    await tester.pumpAndSettle();
    expect(find.text("That would take the advance over this person's limit."), findsOneWidget);
  });

  testWidgets('chowk labour shows the amount and saves', (tester) async {
    final repo = await pumpTab(tester, const PaymentsTab());
    await tester.tap(find.byKey(const Key('payments.chowk')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('chowk.trade')), 'Mason');
    await tester.enterText(find.byKey(const Key('chowk.count')), '3');
    await tester.enterText(find.byKey(const Key('chowk.rate')), '900');
    await tester.enterText(find.byKey(const Key('chowk.days')), '2');
    await tester.pumpAndSettle();
    expect(find.text('₹5,400'), findsOneWidget);
    await tester.tap(find.byKey(const Key('chowk.save')));
    await tester.pumpAndSettle();
    final args = repo.last('addChowkEntry');
    expect([args[0], ...args.skip(2)], ['p1', 'Mason', 3, 90000, 2.0]);
  });

  testWidgets('no Confirm on a payment I marked paid', (tester) async {
    await pumpTab(tester, const PaymentsTab(), payments: [
      Payment(
          id: 'pay1', party: PaymentParty.contractor, contractorId: 'k1', kind: PaymentKind.contractorRequest,
          status: PaymentStatus.pendingVerification, amountPaise: 5000000, partyName: 'Ganesh', markedByMe: true,
          createdAt: DateTime(2026, 11, 25)),
      Payment(
          id: 'pay2', party: PaymentParty.contractor, contractorId: 'k1', kind: PaymentKind.contractorRequest,
          status: PaymentStatus.pendingVerification, amountPaise: 100000, partyName: 'Ganesh',
          createdAt: DateTime(2026, 11, 25)),
    ]);
    expect(find.byKey(const Key('payment.confirm.pay1')), findsNothing);
    expect(find.byKey(const Key('payment.confirm.pay2')), findsOneWidget);
  });
}
