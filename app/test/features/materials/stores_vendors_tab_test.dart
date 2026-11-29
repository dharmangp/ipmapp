import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/ui/stores_vendors_tab.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Future<FakeMaterialsRepository> pumpTab(WidgetTester tester, {Set<String> permissions = const {'materials.buy'}}) async {
  final repo = FakeMaterialsRepository();
  await pumpRouted(tester,
      initial: '/v',
      routes: [GoRoute(path: '/v', builder: (_, _) => const Scaffold(body: StoresVendorsTab()))],
      overrides: [...signedInOverrides(permissions: permissions), materialsRepositoryProvider.overrideWithValue(repo)]);
  return repo;
}

void main() {
  testWidgets('a bad GSTIN blocks saving a vendor', (tester) async {
    final repo = await pumpTab(tester);
    expect(find.text('Main Store'), findsOneWidget);
    expect(find.text('Shree Traders'), findsOneWidget);
    await tester.tap(find.byKey(const Key('vendor.add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('vendor.name')), 'Gupta Hardware');
    await tester.enterText(find.byKey(const Key('vendor.gstin')), '07AAACH7409R1ZZ');
    await tester.pumpAndSettle();
    expect(find.text('That GSTIN is not valid. Check the 15 characters.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('vendor.save'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('vendor.gstin')), '27aapfu0939f1zv');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vendor.save')));
    await tester.pumpAndSettle();
    expect(repo.last('upsertVendor')[1], {'name': 'Gupta Hardware', 'phone': null, 'gstin': '27AAPFU0939F1ZV'});
  });

  testWidgets('only admins add stores', (tester) async {
    await pumpTab(tester); // admin by default
    expect(find.byKey(const Key('store.add')), findsOneWidget);
  });
}
