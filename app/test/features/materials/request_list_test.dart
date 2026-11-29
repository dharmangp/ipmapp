import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/stock.dart';
import 'package:ipmapp/features/materials/ui/request_list.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('filter chips query the server and waiting requests are badged', (tester) async {
    final repo = FakeMaterialsRepository()
      ..requests = [fakeRequestSummary('r1', 42, waitingDays: 3), fakeRequestSummary('r2', 43, waitingDays: 1)];
    await pumpRouted(tester,
        initial: '/m',
        routes: [
          GoRoute(path: '/m', builder: (_, _) => const Scaffold(body: RequestList())),
          stubRoute('/materials/requests/:id'),
        ],
        overrides: [
          ...signedInOverrides(permissions: const {'approvals.approve'}),
          materialsRepositoryProvider.overrideWithValue(repo),
        ]);
    expect(repo.last('listMaterialRequests'), ['f1', 'all']);
    await tester.tap(find.byKey(const Key('filter.to_approve')));
    await tester.pumpAndSettle();
    expect(repo.last('listMaterialRequests'), ['f1', 'to_approve']);
    expect(find.text('Waiting 3 days'), findsOneWidget);
    expect(find.text('Waiting 1 day'), findsNothing);
    await tester.tap(find.byKey(const Key('request.r1')));
    await tester.pumpAndSettle();
    expect(find.text('route:/materials/requests/r1'), findsOneWidget);
  });

  testWidgets('a project filter keeps only that project', (tester) async {
    final repo = FakeMaterialsRepository()
      ..requests = [
        fakeRequestSummary('r1', 42),
        fakeRequestSummary('r2', 43, location: const StockLocation.project('p2'), locationName: 'Kapoor Villa'),
      ];
    await pumpRouted(tester,
        initial: '/m',
        routes: [GoRoute(path: '/m', builder: (_, _) => const Scaffold(body: RequestList(projectId: 'p1')))],
        overrides: [
          ...signedInOverrides(),
          materialsRepositoryProvider.overrideWithValue(repo),
        ]);
    expect(find.byKey(const Key('request.r1')), findsOneWidget);
    expect(find.byKey(const Key('request.r2')), findsNothing);
  });
}
