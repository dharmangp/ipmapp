import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/home/ui/home_page.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/stock.dart';
import 'package:ipmapp/features/materials/ui/project_materials_tab.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Future<void> pumpHome(WidgetTester tester, FakeMaterialsRepository repo, {Set<String> permissions = const {'approvals.approve'}}) =>
    pumpRouted(tester,
        initial: '/',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Scaffold(body: HomePage())),
          stubRoute('/materials'),
        ],
        overrides: [
          ...signedInOverrides(permissions: permissions),
          materialsRepositoryProvider.overrideWithValue(repo),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        ]);

void main() {
  testWidgets('stock watch card shows low items in red', (tester) async {
    final repo = FakeMaterialsRepository()
      ..watch = const [
        LocatedStock(itemId: 'cem', name: 'Cement', unit: 'bag', locationName: 'Sharma Residence',
            location: StockLocation.project('p1'), qty: 15, minQty: 30, low: true),
        LocatedStock(itemId: 'cem', name: 'Cement', unit: 'bag', locationName: 'Main Store',
            location: StockLocation.store('s1'), qty: 20, low: false),
      ];
    await pumpHome(tester, repo);
    final low = tester.widget<Text>(find.text('Cement · Sharma Residence · 15 bag'));
    expect(low.style?.color, Theme.of(tester.element(find.byType(HomePage))).colorScheme.error);
    expect(find.text('Cement · Main Store · 20 bag'), findsOneWidget);
  });

  testWidgets('approvals card counts waiting requests', (tester) async {
    final repo = FakeMaterialsRepository()
      ..requests = [
        fakeRequestSummary('r1', 1, waitingDays: 4),
        fakeRequestSummary('r2', 2, waitingDays: 1),
        fakeRequestSummary('r3', 3),
      ];
    await pumpHome(tester, repo);
    expect(find.text('3 requests waiting for approval · oldest 4 days'), findsOneWidget);
  });

  testWidgets('both cards hide when empty', (tester) async {
    await pumpHome(tester, FakeMaterialsRepository());
    expect(find.byKey(const Key('home.stockWatch')), findsNothing);
    expect(find.byKey(const Key('home.approvals')), findsNothing);
  });

  testWidgets('project Materials tab lists only that project', (tester) async {
    final repo = FakeMaterialsRepository()
      ..requests = [
        fakeRequestSummary('r1', 1),
        fakeRequestSummary('r2', 2, location: const StockLocation.project('p2'), locationName: 'Kapoor Villa'),
      ];
    await pumpRouted(tester,
        initial: '/p',
        routes: [GoRoute(path: '/p', builder: (_, _) => Scaffold(body: ProjectMaterialsTab(project: fakeDetail())))],
        overrides: [
          ...signedInOverrides(permissions: const {'materials.request'}),
          materialsRepositoryProvider.overrideWithValue(repo),
        ]);
    expect(find.byKey(const Key('request.r1')), findsOneWidget);
    expect(find.byKey(const Key('request.r2')), findsNothing);
    expect(find.byKey(const Key('project.newRequest')), findsOneWidget);
  });
}
