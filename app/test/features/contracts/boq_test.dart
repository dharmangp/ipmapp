import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/import/xlsx.dart';
import 'package:ipmapp/core/import/xlsx_import.dart';
import 'package:ipmapp/features/boq/data/boq_repository.dart';
import 'package:ipmapp/features/boq/models/boq.dart';
import 'package:ipmapp/features/boq/ui/boq_import_page.dart';
import 'package:ipmapp/features/boq/ui/boq_tab.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_boq_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

BoqSummary _summary({bool money = true}) => BoqSummary.fromJson({
      'lines': [
        {'id': 'l1', 'item': 'Kitchen shutters', 'category': 'Kitchen', 'unit': 'sqm', 'qty': 12, 'change_qty': 3, 'contract_qty': 15,
          'measured_qty': 12, 'billed_qty': 0, 'billable_qty': 12, 'pct': 80,
          'rate_paise': money ? 420000 : null, 'contract_paise': money ? 6300000 : null, 'done_paise': money ? 5040000 : null,
          'billed_paise': money ? 0 : null},
      ],
      'totals': {'contract_paise': money ? 6300000 : null, 'done_paise': money ? 5040000 : null, 'billed_paise': money ? 0 : null},
    });

class _Pickers extends Pickers {
  @override
  Future<PickedFile?> spreadsheet() async => PickedFile(
        name: 'boq.xlsx',
        bytes: writeXlsx('BOQ', [
          ['Item', 'Unit', 'Qty'],
          ['Kitchen shutters', 'sqm', '12'],
          ['Wardrobe', 'nos', '2'],
          ['Bad row', 'nos', 'abc'],
        ]),
        mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
}

Future<FakeBoqRepository> _pump(WidgetTester tester, String initial, {Set<String> perms = const {'boq.manage', 'boq.measure'}, bool money = true}) async {
  final repo = FakeBoqRepository();
  repo.results['boqSummary'] = () => Future.value(_summary(money: money));
  repo.results['recordMbEntry'] = () => Future.value('e1');
  repo.results['createRunningBill'] = () => Future.value('i9');
  repo.results['importBoq'] = () => Future.value(BoqImportResult.fromJson({'inserted': 2, 'invalid': [2], 'mismatched': []}));
  await pumpRouted(tester,
      initial: initial,
      size: const Size(1000, 1600),
      routes: [
        GoRoute(path: '/boq', builder: (_, _) => Scaffold(body: BoqTab(project: fakeDetail(canViewMoney: money)))),
        GoRoute(path: '/projects/:id/boq/import', builder: (_, s) => BoqImportPage(projectId: s.pathParameters['id']!)),
        stubRoute('/money/invoice/:id'),
      ],
      overrides: [
        ...signedInOverrides(permissions: perms),
        boqRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        pickersProvider.overrideWithValue(_Pickers()),
        importMappingStoreProvider.overrideWithValue(MemoryMappingStore()),
      ]);
  return repo;
}

void main() {
  testWidgets('lines show measured against contract; money only with rights', (tester) async {
    await _pump(tester, '/boq');
    expect(find.text('Kitchen shutters · 12 / 15 sqm'), findsOneWidget);
    expect(find.textContaining('₹63,000'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, '/boq', perms: const {'boq.measure'}, money: false);
    expect(find.text('Kitchen shutters · 12 / 15 sqm'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
    expect(find.byKey(const Key('boq.import')), findsNothing);
  });

  testWidgets('measure records today\'s quantity; zero keeps Save disabled', (tester) async {
    final repo = await _pump(tester, '/boq');
    await tester.tap(find.byKey(const Key('boq.measure.l1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('measure.save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('measure.qty')), '6');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('measure.save')));
    await tester.pumpAndSettle();
    expect(repo.last('recordMbEntry'), ['l1', _today(), 6.0, null]);
  });

  testWidgets('import maps the sheet and imports into a new phase', (tester) async {
    final repo = await _pump(tester, '/projects/p1/boq/import');
    await tester.tap(find.byKey(const Key('boqimport.pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import.confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('boqimport.go')));
    await tester.pumpAndSettle();
    final args = repo.last('importBoq');
    expect(args[0], 'p1');
    final p = args[1] as Map;
    expect(p['target'], {'kind': 'new_phase'});
    final lines = p['lines'] as List;
    expect(lines, hasLength(3));
    expect(lines.first, {'item': 'Kitchen shutters', 'unit': 'sqm', 'qty': 12});
    expect(find.text('2 added · 1 skipped · 0 rate ≠ amount'), findsOneWidget);
  });

  testWidgets('a running bill bills up to the billable quantity and opens the invoice', (tester) async {
    final repo = await _pump(tester, '/boq', perms: const {'boq.manage', 'accounts.manage'});
    await tester.tap(find.byKey(const Key('boq.runningBill')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bill.qty.l1')), '13');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('bill.create'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('bill.qty.l1')), '8');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bill.create')));
    await tester.pumpAndSettle();
    expect(repo.last('createRunningBill'), [
      'p1',
      {
        'lines': [
          {'boq_line_id': 'l1', 'qty': 8, 'gst_rate': 18},
        ],
      },
    ]);
    expect(find.text('route:/money/invoice/i9'), findsOneWidget);
  });

  testWidgets('an over-billing refusal shows its message', (tester) async {
    final repo = await _pump(tester, '/boq');
    repo.failNext['createRunningBill'] = const PostgrestException(message: 'over_billed');
    await tester.tap(find.byKey(const Key('boq.runningBill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bill.create')));
    await tester.pumpAndSettle();
    expect(find.text('More than the measured quantity would be billed.'), findsOneWidget);
  });

  testWidgets('a PM without accounts rights gets a note instead of the invoice', (tester) async {
    await _pump(tester, '/boq');
    await tester.tap(find.byKey(const Key('boq.runningBill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bill.create')));
    await tester.pumpAndSettle();
    expect(find.text('route:/money/invoice/i9'), findsNothing);
    expect(find.text('Bill draft created and sent to accounts to check and issue.'), findsOneWidget);
  });

  testWidgets('an accountant without boq.manage can raise a running bill', (tester) async {
    await _pump(tester, '/boq', perms: const {'accounts.manage'});
    expect(find.byKey(const Key('boq.runningBill')), findsOneWidget);
  });
}
