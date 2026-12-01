import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/request.dart';
import 'package:ipmapp/features/materials/ui/request_edit_page.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

class FakePickers extends Pickers {
  int photoCalls = 0;

  @override
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async {
    photoCalls++;
    return [PickedFile(name: 'putty.jpg', bytes: Uint8List.fromList([1, 2, 3]), mime: 'image/jpeg')];
  }
}

Future<FakeMaterialsRepository> pumpForm(WidgetTester tester,
    {String initial = '/materials/requests/new',
    List<AppRole> roles = const [AppRole.siteEngineer],
    Set<String> permissions = const {'materials.request'},
    FakeMaterialsRepository? repo,
    Pickers? pickers}) async {
  repo ??= FakeMaterialsRepository();
  final projects = FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence'), fakeSummary('p2', 'Kapoor Villa')];
  await pumpRouted(tester,
      initial: initial,
      routes: [
        GoRoute(
          path: '/materials/requests/new',
          builder: (_, s) => RequestEditPage(
            projectId: s.uri.queryParameters['project'],
            storeId: s.uri.queryParameters['store'],
            activityId: s.uri.queryParameters['activity'],
          ),
        ),
        stubRoute('/materials/requests/:id'),
      ],
      overrides: [
        ...signedInOverrides(roles: roles, permissions: permissions),
        materialsRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(projects),
        pickersProvider.overrideWithValue(pickers ?? FakePickers()),
      ]);
  return repo;
}

Future<void> addItem(WidgetTester tester, String search, String name) async {
  await tester.enterText(find.byKey(const Key('request.itemSearch')), search);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

FilledButton submitButton(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(const Key('request.submit')));

void main() {
  testWidgets('choose a project, add cement and submit', (tester) async {
    final repo = await pumpForm(tester);
    await tester.tap(find.byKey(const Key('request.location')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sharma Residence').last);
    await tester.pumpAndSettle();
    await addItem(tester, 'Cem', 'Cement OPC 53');
    await tester.enterText(find.byKey(const Key('line.qty.0')), '50');
    await tester.enterText(find.byKey(const Key('line.rate.0')), '420');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('request.submit')));
    await tester.pumpAndSettle();

    expect(repo.last('createMaterialRequest'), [
      'f1',
      {'project_id': 'p1'},
      RequestKind.standard,
      RequestUrgency.normal,
      [
        {'item_id': 'cem', 'qty': 50, 'rate_paise': 42000},
      ],
      null,
      null,
    ]);
    expect(repo.last('submitRequest'), ['new-r']);
    expect(find.text('route:/materials/requests/new-r'), findsOneWidget);
  });

  testWidgets('warns when the item was ordered here recently', (tester) async {
    final repo = FakeMaterialsRepository()
      ..recentOrders = const [RecentOrder(itemId: 'cem', recentCount: 2, lastRatePaise: 42000, lastVendor: 'Shree Traders')];
    await pumpForm(tester, initial: '/materials/requests/new?project=p1', repo: repo);
    await addItem(tester, 'Cem', 'Cement OPC 53');
    expect(find.text('Ordered 2 times here in the last 14 days · last ₹420/bag from Shree Traders'), findsOneWidget);
  });

  testWidgets('submit needs a line with a quantity above zero', (tester) async {
    await pumpForm(tester, initial: '/materials/requests/new?project=p1');
    expect(submitButton(tester).onPressed, isNull);
    await addItem(tester, 'TMT', 'TMT 12mm');
    await tester.enterText(find.byKey(const Key('line.qty.0')), '0');
    await tester.pumpAndSettle();
    expect(submitButton(tester).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('line.qty.0')), '8.2');
    await tester.pumpAndSettle();
    expect(submitButton(tester).onPressed, isNotNull);
  });

  testWidgets('labour sees the photo form; a photo is required', (tester) async {
    final pickers = FakePickers();
    final repo = await pumpForm(tester,
        initial: '/materials/requests/new?project=p1',
        roles: const [AppRole.labour],
        permissions: const {'materials.photo_request'},
        pickers: pickers);
    expect(find.byKey(const Key('request.itemSearch')), findsNothing);
    expect(submitButton(tester).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('request.remarks')), '10 bags of putty');
    await tester.tap(find.byKey(const Key('request.addPhotos')));
    await tester.pumpAndSettle();
    expect(submitButton(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('request.submit')));
    await tester.pumpAndSettle();
    final args = repo.last('createMaterialRequest');
    expect(args[2], RequestKind.photo);
    expect(args[4], isEmpty);
    expect(args[5], '10 bags of putty');
    expect(repo.last('uploadRequestFile'), ['f1', 'new-r', 'putty.jpg', RequestFileKind.photo]);
    expect(repo.count('submitRequest'), 1);
  });

  testWidgets('an activity link is sent with the request', (tester) async {
    final repo = await pumpForm(tester, initial: '/materials/requests/new?project=p1&activity=a14');
    await addItem(tester, 'Cem', 'Cement OPC 53');
    await tester.enterText(find.byKey(const Key('line.qty.0')), '10');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('request.saveDraft')));
    await tester.pumpAndSettle();
    expect(repo.last('createMaterialRequest').last, 'a14');
    expect(repo.count('submitRequest'), 0);
  });
}
