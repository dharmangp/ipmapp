import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/ffe/data/ffe_repository.dart';
import 'package:ipmapp/features/ffe/models/ffe_item.dart';
import 'package:ipmapp/features/ffe/ui/ffe_tab.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_ffe_repository.dart';
import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Future<(FakeFfeRepository, FakeMaterialsRepository)> pumpFfe(WidgetTester tester, {bool canEdit = true}) async {
  final ffe = FakeFfeRepository()
    ..canEdit = canEdit
    ..items = [
      fakeFfe('f1', 'Sofa 3-seater', budgetRatePaise: 4500000, status: FfeStatus.approved),
      fakeFfe('f2', 'Wardrobe shutters', room: 'Master Bedroom', supplyMode: FfeSupplyMode.inHouse, status: FfeStatus.approved),
      fakeFfe('f3', 'Pendant light', room: 'Master Bedroom', category: FfeCategory.lighting),
    ];
  final materials = FakeMaterialsRepository()..details['r3'] = fakeRequest(id: 'r3', number: 44);
  await pumpRouted(tester,
      initial: '/f',
      routes: [
        GoRoute(path: '/f', builder: (_, _) => Scaffold(body: FfeTab(project: fakeDetail()))),
        stubRoute('/materials/requests/:id'),
      ],
      overrides: [
        ...signedInOverrides(permissions: const {'ffe.manage', 'materials.request'}),
        ffeRepositoryProvider.overrideWithValue(ffe),
        materialsRepositoryProvider.overrideWithValue(materials),
      ]);
  return (ffe, materials);
}

void main() {
  testWidgets('rooms show item counts and budget', (tester) async {
    await pumpFfe(tester);
    expect(find.text('1 item · Budget ₹45,000'), findsOneWidget);
    expect(find.text('2 items · Budget ₹0'), findsOneWidget);
  });

  testWidgets('select mode offers only approved bought lines and orders them', (tester) async {
    final (ffe, _) = await pumpFfe(tester);
    await tester.tap(find.byKey(const Key('ffe.select')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ffe.check.f1')), findsOneWidget);
    expect(find.byKey(const Key('ffe.check.f2')), findsNothing); // in-house
    expect(find.byKey(const Key('ffe.check.f3')), findsNothing); // not approved
    await tester.tap(find.byKey(const Key('ffe.check.f1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ffe.order')));
    await tester.pumpAndSettle();
    expect(ffe.calls['orderFfeItems']!.last, [['f1']]);
    expect(find.text('Draft MR-0044 created'), findsOneWidget);
  });

  testWidgets('category filter narrows the list', (tester) async {
    await pumpFfe(tester);
    await tester.tap(find.byKey(const Key('ffe.cat.lighting')));
    await tester.pumpAndSettle();
    expect(find.text('Pendant light'), findsOneWidget);
    expect(find.text('Sofa 3-seater'), findsNothing);
  });

  testWidgets('without the right there is no add or import', (tester) async {
    await pumpFfe(tester, canEdit: false);
    expect(find.byKey(const Key('ffe.add')), findsNothing);
    expect(find.byKey(const Key('ffe.import')), findsNothing);
    expect(find.byKey(const Key('ffe.select')), findsNothing);
    expect(find.byKey(const Key('ffe.exportXlsx')), findsOneWidget);
  });
}
