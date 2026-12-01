import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

Future<FakeLabourRepository> pumpTab(WidgetTester tester, Widget tab) async {
  final repo = FakeLabourRepository();
  repo.results['listPeople'] = () async => <Person>[const Worker(id: 'w1', name: 'Ramesh', payType: PayType.daily)];
  repo.results['personBalance'] = () async => const Balance(earned: 335000, paid: 0, inProcess: 0, advance: 0);
  repo.results['listPayments'] = () async => [
        Payment(
            id: 'pay2', party: PaymentParty.worker, workerId: 'w1', kind: PaymentKind.wage,
            status: PaymentStatus.pendingVerification, amountPaise: 5000000, partyName: 'Ramesh', createdAt: DateTime(2026, 11, 26)),
      ];
  repo.results['personDays'] = () async => <DaySummary>[];
  await pumpRouted(tester,
      initial: '/t',
      routes: [GoRoute(path: '/t', builder: (_, _) => Scaffold(body: tab))],
      overrides: [
        ...signedInOverrides(roles: const [AppRole.accountant], permissions: const {'payroll.manage', 'labour.manage'}),
        labourRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
      ]);
  return repo;
}

void main() {
  testWidgets('Review I6: a mistaken payment can be voided with a reason', (tester) async {
    final repo = await pumpTab(tester, const PaymentsTab());
    await tester.tap(find.byKey(const Key('payment.void.pay2')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('void.reason')), 'Typo: was ₹5,000');
    await tester.tap(find.byKey(const Key('void.confirm')));
    await tester.pumpAndSettle();
    expect(repo.last('rejectPayment'), ['pay2', 'Typo: was ₹5,000']);
  });

  testWidgets('Review I9: the person sheet offers the ledger and monthly report PDFs', (tester) async {
    final repo = await pumpTab(tester, const PeopleTab());
    await tester.tap(find.text('Ramesh'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('person.ledger')), findsOneWidget);
    expect(find.byKey(const Key('person.report')), findsOneWidget);
    await tester.tap(find.byKey(const Key('person.report')));
    await tester.pumpAndSettle();
    expect(repo.count('personDays'), 1);
  });
}
