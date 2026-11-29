import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/home/ui/home_page.dart';
import 'package:ipmapp/features/labour/data/labour_repository.dart';
import 'package:ipmapp/features/labour/logic/labour_pdf.dart';
import 'package:ipmapp/features/labour/models/labour.dart';
import 'package:ipmapp/features/labour/ui/salary_tab.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_labour_repository.dart';
import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

const line = SalaryLine(
  workerId: 'w5', workerName: 'Ramesh', paidUnits: 4.5, grossPaise: 315000, otPaise: 20000, allowancesPaise: 0,
  deductionsPaise: 0, advanceRecoveredPaise: 165000, paidInMonthPaise: 0, netPaise: 170000);
final sheet = SalarySheet(id: 's1', month: DateTime(2026, 11), status: SalarySheetStatus.draft, lines: const [line]);

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  test('the three PDFs are PDFs', () async {
    for (final bytes in [
      await payslipPdf(l10n, sheet, line, 'Mehta Interiors'),
      await monthlyLabourReportPdf(l10n, 'Mehta Interiors', DateTime(2026, 11),
          [DaySummary(date: DateTime(2026, 11, 2), dayType: AttendanceDayType.present)], 'Ramesh'),
      await ledgerPdf(l10n, 'Ramesh', [
        Payment(id: 'p', party: PaymentParty.worker, kind: PaymentKind.advance, status: PaymentStatus.confirmed,
            amountPaise: 165000, createdAt: DateTime(2026, 10, 31)),
      ], 335000),
    ]) {
      expect(ascii.decode(bytes.sublist(0, 4)), '%PDF');
    }
  });

  testWidgets('the salary tab approves a draft and shows recovery', (tester) async {
    final repo = FakeLabourRepository();
    repo.results['salarySheetFor'] = () async => sheet;
    await pumpRouted(tester,
        initial: '/s',
        routes: [GoRoute(path: '/s', builder: (_, _) => Scaffold(body: SalaryTab(initialMonth: DateTime(2026, 11))))],
        overrides: [
          ...signedInOverrides(permissions: const {'payroll.manage'}),
          labourRepositoryProvider.overrideWithValue(repo),
        ]);
    expect(find.text('₹1,700'), findsOneWidget);
    expect(find.text('₹1,650'), findsOneWidget);
    await tester.tap(find.byKey(const Key('salary.approve')));
    await tester.pumpAndSettle();
    expect(repo.last('approveSalarySheet'), ['s1']);
  });

  testWidgets('home shows labour alerts', (tester) async {
    final repo = FakeLabourRepository();
    repo.results['labourAlerts'] = () async => const LabourAlerts(offSiteToday: 2, missedPunchOuts: 1, doubleBookingsTomorrow: 0);
    await pumpRouted(tester,
        initial: '/',
        routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold(body: HomePage())), stubRoute('/labour')],
        overrides: [
          ...signedInOverrides(permissions: const {'attendance.mark'}),
          labourRepositoryProvider.overrideWithValue(repo),
          materialsRepositoryProvider.overrideWithValue(FakeMaterialsRepository()),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        ]);
    expect(find.text('2 off-site punches today'), findsOneWidget);
    expect(find.text('1 missed punch-out'), findsOneWidget);
    expect(find.textContaining('double booking'), findsNothing);
  });
}
