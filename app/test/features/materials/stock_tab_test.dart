import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/stock.dart';
import 'package:ipmapp/features/materials/ui/stock_tab.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

const site = StockLocation.project('p1');

FakeMaterialsRepository stockRepo() => FakeMaterialsRepository()
  ..levels = const [
    StockLevel(itemId: 'cem', name: 'Cement OPC 53', unit: 'bag', qty: 15, minQty: 30, low: true),
    StockLevel(itemId: 'sand', name: 'River sand', unit: 'cft', qty: 18, low: false),
  ]
  ..timeline = [
    TimelineEntry(at: DateTime(2026, 12, 3), kind: StockMoveKind.transferOut, qty: -20, balance: 15, ref: 'TR-0002'),
    TimelineEntry(at: DateTime(2026, 12, 2), kind: StockMoveKind.adjustment, qty: 10, balance: 35, reason: 'Recount'),
    TimelineEntry(at: DateTime(2026, 12, 1), kind: StockMoveKind.delivery, qty: 25, balance: 25, ref: 'MR-0001'),
  ]
  ..transfers = [
    TransferSummary(
      id: 'tr1',
      number: 3,
      status: TransferStatus.requested,
      fromName: 'Sharma Residence',
      toName: 'Main Store',
      from: site,
      to: const StockLocation.store('s1'),
      lineCount: 1,
      createdAt: DateTime(2026, 12, 3),
    ),
  ];

Future<FakeMaterialsRepository> pumpStock(WidgetTester tester, {FakeMaterialsRepository? repo}) async {
  repo ??= stockRepo();
  await pumpRouted(tester,
      initial: '/s',
      routes: [GoRoute(path: '/s', builder: (_, _) => const Scaffold(body: StockTab()))],
      overrides: [
        ...signedInOverrides(permissions: const {'stock.adjust', 'materials.request'}),
        materialsRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
      ]);
  return repo;
}

void main() {
  testWidgets('low items are flagged', (tester) async {
    final repo = await pumpStock(tester);
    expect(repo.last('stockLevels'), [site]);
    expect(find.descendant(of: find.byKey(const Key('stock.item.cem')), matching: find.text('Low')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stock.item.sand')), matching: find.text('Low')), findsNothing);
    expect(find.text('15 bag'), findsOneWidget);
  });

  testWidgets('an adjustment needs a reason', (tester) async {
    final repo = await pumpStock(tester);
    await tester.tap(find.byKey(const Key('stock.adjust.cem')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('adjust.qty')), '10');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('adjust.save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('adjust.reason')), 'Recount');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust.save')));
    await tester.pumpAndSettle();
    expect(repo.last('adjustStock'), [site, 'cem', StockMoveKind.adjustment, 10, 'Recount']);
  });

  testWidgets('pickup without enough stock names the site', (tester) async {
    final repo = stockRepo()..throwOn['pickupTransfer'] = const PostgrestException(message: 'insufficient_stock');
    await pumpStock(tester, repo: repo);
    await tester.scrollUntilVisible(find.byKey(const Key('transfer.pickup.tr1')), 200);
    await tester.tap(find.byKey(const Key('transfer.pickup.tr1')));
    await tester.pumpAndSettle();
    expect(find.text('Not enough stock at Sharma Residence for that.'), findsOneWidget);
  });

  testWidgets('the star watches an item', (tester) async {
    final repo = await pumpStock(tester);
    await tester.tap(find.byKey(const Key('stock.watch.cem')));
    await tester.pumpAndSettle();
    expect(repo.last('setStockWatch'), ['cem', true]);
  });

  testWidgets('the timeline lists balances newest first', (tester) async {
    await pumpStock(tester);
    await tester.tap(find.text('Cement OPC 53'));
    await tester.pumpAndSettle();
    final ys = [for (final t in ['15 bag', '35 bag', '25 bag']) tester.getTopLeft(find.text(t).last).dy];
    expect(ys[0] < ys[1] && ys[1] < ys[2], isTrue);
    expect(find.text('Recount'), findsOneWidget);
  });
}
