import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/ffe/data/ffe_repository.dart';
import 'package:ipmapp/features/ffe/ui/ffe_tab.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/catalog.dart';
import 'package:ipmapp/features/materials/models/request.dart';
import 'package:ipmapp/features/materials/models/stock.dart';
import 'package:ipmapp/features/materials/ui/catalogue_tab.dart';
import 'package:ipmapp/features/materials/ui/request_detail_page.dart';
import 'package:ipmapp/features/materials/ui/request_list.dart';
import 'package:ipmapp/features/materials/ui/stock_tab.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_ffe_repository.dart';
import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Future<void> pumpWidget(WidgetTester tester, Widget body, FakeMaterialsRepository repo,
        {Set<String> permissions = const {}, FakeFfeRepository? ffe}) =>
    pumpRouted(tester,
        initial: '/x',
        routes: [GoRoute(path: '/x', builder: (_, _) => Scaffold(body: body)), stubRoute('/materials/requests/:id')],
        overrides: [
          ...signedInOverrides(permissions: permissions),
          materialsRepositoryProvider.overrideWithValue(repo),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
          if (ffe != null) ffeRepositoryProvider.overrideWithValue(ffe),
        ]);

void main() {
  test('hidden rates parse as null', () {
    final r = MaterialRequest.fromJson({
      'id': 'r1', 'firm_id': 'f1', 'number': 1, 'project_id': 'p1', 'store_id': null, 'project_name': 'P', 'kind': 'standard',
      'status': 'draft', 'urgency': 'normal', 'created_at': '2026-12-02T10:00:00Z', 'can_view_rates': false,
      'lines': [
        {'id': 'l1', 'position': 1, 'item_id': 'c', 'item_name': 'Cement', 'unit': 'bag', 'qty': 50, 'rate_paise': null, 'rate_status': 'pending'},
      ],
    });
    expect(r.canViewRates, isFalse);
    expect(r.lines.single.ratePaise, isNull);
    expect(r.totalPaise, isNull);
  });

  testWidgets('request detail hides rates when the server hides them', (tester) async {
    final repo = FakeMaterialsRepository()
      ..details['r1'] = fakeRequest(
          canViewRates: false, lines: [fakeLine('l1', fakeCement, 50, null), fakeLine('l2', fakeTmt, 200, null)]);
    await pumpWidget(tester, const RequestDetailPage(requestId: 'r1'), repo);
    expect(find.text('50 bag'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
  });

  testWidgets('request list hides a hidden total', (tester) async {
    final repo = FakeMaterialsRepository()..requests = [fakeRequestSummary('r1', 1, totalPaise: null)];
    await pumpWidget(tester, const RequestList(), repo);
    expect(find.byKey(const Key('request.r1')), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
  });

  testWidgets('FF&E rooms show counts only when budgets are hidden', (tester) async {
    final ffe = FakeFfeRepository()
      ..canEdit = false
      ..items = [fakeFfe('f1', 'Sofa', canViewRates: false)];
    await pumpWidget(tester, FfeTab(project: fakeDetail()), FakeMaterialsRepository(), ffe: ffe);
    expect(find.text('1 item'), findsOneWidget);
    expect(find.textContaining('Budget'), findsNothing);
  });

  testWidgets('merge only offers items with the kept item\'s unit', (tester) async {
    final repo = FakeMaterialsRepository()
      ..catalog = const [
        CatalogItem(id: 'A', name: 'Gypsum board', unit: 'nos'),
        CatalogItem(id: 'B', name: 'Gypsum Board 12.5mm', unit: 'nos'),
        CatalogItem(id: 'C', name: 'Sand', unit: 'cft'),
      ];
    await pumpWidget(tester, const CatalogueTab(), repo, permissions: const {'catalog.manage'});
    await tester.tap(find.byKey(const Key('catalogue.merge')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('merge.keep.A')));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(find.byKey(const Key('merge.take.B'))).onChanged, isNotNull);
    expect(tester.widget<Checkbox>(find.byKey(const Key('merge.take.C'))).onChanged, isNull);
  });

  testWidgets('opening stock can be added for an item not yet held here', (tester) async {
    final repo = FakeMaterialsRepository();
    await pumpWidget(tester, const StockTab(), repo, permissions: const {'stock.adjust'});
    await tester.tap(find.byKey(const Key('stock.addItem')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addItem.pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cement OPC 53 · bag').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addItem.adjust')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('adjust.qty')), '100');
    await tester.enterText(find.byKey(const Key('adjust.reason')), 'Opening stock');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust.save')));
    await tester.pumpAndSettle();
    expect(repo.last('adjustStock'), [const StockLocation.project('p1'), 'cem', StockMoveKind.adjustment, 100, 'Opening stock']);
  });
}
