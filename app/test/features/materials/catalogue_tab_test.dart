import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/catalog.dart';
import 'package:ipmapp/features/materials/ui/catalogue_tab.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Future<FakeMaterialsRepository> pumpCatalogue(WidgetTester tester,
    {Set<String> permissions = const {'catalog.manage'}, FakeMaterialsRepository? repo}) async {
  repo ??= FakeMaterialsRepository();
  await pumpRouted(tester,
      initial: '/c',
      routes: [GoRoute(path: '/c', builder: (_, _) => const Scaffold(body: CatalogueTab()))],
      overrides: [
        ...signedInOverrides(permissions: permissions),
        materialsRepositoryProvider.overrideWithValue(repo),
      ]);
  return repo;
}

void main() {
  testWidgets('search matches brand as well as name', (tester) async {
    await pumpCatalogue(tester);
    expect(find.text('TMT 12mm'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('catalogue.search')), 'ultra');
    await tester.pumpAndSettle();
    expect(find.text('Cement OPC 53'), findsOneWidget);
    expect(find.text('TMT 12mm'), findsNothing);
  });

  testWidgets('add an item with a rate in rupees', (tester) async {
    final repo = await pumpCatalogue(tester);
    await tester.tap(find.byKey(const Key('catalogue.add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item.name')), 'Wall putty');
    await tester.enterText(find.byKey(const Key('item.unit')), 'kg');
    await tester.enterText(find.byKey(const Key('item.rate')), '650');
    await tester.tap(find.byKey(const Key('item.save')));
    await tester.pumpAndSettle();
    final item = repo.last('upsertCatalogItem')[1]! as Map<String, dynamic>;
    expect(item['name'], 'Wall putty');
    expect(item['unit'], 'kg');
    expect(item['default_rate_paise'], 65000);
    expect(item.containsKey('id'), isFalse);
  });

  testWidgets('merge keeps the chosen item', (tester) async {
    final repo = await pumpCatalogue(tester,
        repo: FakeMaterialsRepository()
          ..catalog = const [
            CatalogItem(id: 'A', name: 'Gypsum board', unit: 'nos'),
            CatalogItem(id: 'B', name: 'Gypsum Board 12.5mm', unit: 'nos'),
            CatalogItem(id: 'C', name: 'Sand', unit: 'cft'),
          ]);
    await tester.tap(find.byKey(const Key('catalogue.merge')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Merge'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('merge.confirm'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('merge.keep.A')));
    await tester.tap(find.byKey(const Key('merge.take.B')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('merge.confirm')));
    await tester.pumpAndSettle();
    expect(repo.last('mergeCatalogItems'), ['A', ['B']]);
  });

  testWidgets('without catalog.manage there is nothing to edit', (tester) async {
    await pumpCatalogue(tester, permissions: const {});
    expect(find.byKey(const Key('catalogue.add')), findsNothing);
    expect(find.byKey(const Key('catalogue.import')), findsNothing);
    expect(find.byKey(const Key('catalogue.merge')), findsNothing);
  });
}
