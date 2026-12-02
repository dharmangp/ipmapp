import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/accounts/data/accounts_repository.dart';
import 'package:ipmapp/features/accounts/models/accounts.dart';
import 'package:ipmapp/features/accounts/ui/bill_sheet.dart';
import 'package:ipmapp/features/ai/data/ai_repository.dart';
import 'package:ipmapp/features/dpr/data/dpr_repository.dart';
import 'package:ipmapp/features/dpr/logic/dpr_draft_cache.dart';
import 'package:ipmapp/features/dpr/models/dpr.dart';
import 'package:ipmapp/features/dpr/ui/dpr_page.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/models/stock.dart';
import 'package:ipmapp/features/materials/state/materials_providers.dart';
import 'package:ipmapp/features/materials/ui/request_edit_page.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_accounts_repository.dart';
import '../../helpers/fake_ai_repository.dart';
import '../../helpers/fake_dpr_repository.dart';
import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

final _day = DateTime(2026, 12, 2);

class _Pickers extends Pickers {
  @override
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async =>
      [PickedFile(name: 'bill.jpg', bytes: Uint8List.fromList([1, 2, 3]), mime: 'image/jpeg')];
}

Dpr _dpr() => Dpr.fromJson({
      'id': 'd1', 'project_id': 'p1', 'date': dbDay(_day), 'status': 'draft',
      'work_done': null, 'manpower_note': null, 'hindrances': null, 'safety': null, 'tomorrow_note': null, 'weather': null,
      'shared_with_client': false, 'submitted_by_name': null, 'submitted_at': null,
      'sections': {
        'manpower': {'planned': 0, 'present': 0, 'rows': []},
        'work': [], 'received': [], 'used': [], 'issues': [], 'tomorrow': [], 'transport': [],
      },
    });

Map<String, dynamic> _bill({String? vendorId = 'v1'}) => {
      'vendor_name': 'Shree Traders', 'gstin': '27AAPFU0939F1ZV', 'vendor_id': vendorId, 'bill_no': 'B-77', 'bill_date': '2026-11-30',
      'lines': [
        {'description': 'Plywood 18mm', 'qty': 10, 'rate_paise': 150000, 'gst_rate': 18},
        {'description': 'Laminate', 'qty': 4, 'rate_paise': 90000, 'gst_rate': 12},
      ],
      'taxable_paise': 1860000, 'tax_paise': 313200, 'total_paise': 2173200,
    };

void main() {
  testWidgets('the DPR draft fills work done and hindrances, and nothing is saved until Save', (tester) async {
    final repo = FakeDprRepository();
    repo.results['getDpr'] = () => Future.value(_dpr());
    repo.results['saveDpr'] = () => Future.value('d1');
    final ai = FakeAiRepository();
    ai.results['draft'] = () => Future.value(<String, dynamic>{'work_done': 'Kitchen base units fixed.', 'hindrances': 'Laminate late.'});
    await pumpRouted(tester,
        initial: '/dpr',
        size: const Size(800, 3200),
        routes: [GoRoute(path: '/dpr', builder: (_, _) => DprPage(projectId: 'p1', date: _day)), stubRoute('/projects/:id')],
        overrides: [
          ...signedInOverrides(permissions: const {'dpr.submit'}),
          dprRepositoryProvider.overrideWithValue(repo),
          dprDraftCacheProvider.overrideWithValue(MemoryDprDraftCache()),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
          stockLevelsProvider.overrideWith((ref, loc) async => const <StockLevel>[]),
          aiRepositoryProvider.overrideWithValue(ai),
        ]);
    await tester.tap(find.byKey(const Key('dpr.ai')));
    await tester.pumpAndSettle();
    expect(ai.last('draft'), ['dpr', 'f1', {'project_id': 'p1', 'date': '2026-12-02'}]);
    expect(tester.widget<TextField>(find.byKey(const Key('dpr.workDone'))).controller!.text, 'Kitchen base units fixed.');
    expect(tester.widget<TextField>(find.byKey(const Key('dpr.hindrances'))).controller!.text, 'Laminate late.');
    expect(repo.count('saveDpr'), 0);
    await tester.ensureVisible(find.byKey(const Key('dpr.save')));
    await tester.tap(find.byKey(const Key('dpr.save')));
    await tester.pumpAndSettle();
    expect((repo.last('saveDpr')[2] as DprFields).toJson()['work_done'], 'Kitchen base units fixed.');
  });

  Future<(FakeAccountsRepository, FakeAiRepository)> pumpBill(WidgetTester tester, Map<String, dynamic> draft) async {
    final repo = FakeAccountsRepository();
    repo.results['listCostHeads'] = () async => const [CostHead(id: 'h1', name: 'Material', systemKey: 'material')];
    repo.results['listVendors'] = () async => const [VendorRow(id: 'v1', name: 'Shree Traders'), VendorRow(id: 'v2', name: 'Om Hardware')];
    repo.results['recordPurchaseBill'] = () async => 'b1';
    final ai = FakeAiRepository();
    ai.results['draft'] = () => Future.value(draft);
    await pumpRouted(tester,
        initial: '/t',
        size: const Size(800, 2000),
        routes: [GoRoute(path: '/t', builder: (_, _) => const Scaffold(body: BillSheet(firmId: 'f1')))],
        overrides: [
          ...signedInOverrides(permissions: const {'accounts.manage'}),
          accountsRepositoryProvider.overrideWithValue(repo),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
          pickersProvider.overrideWithValue(_Pickers()),
          aiRepositoryProvider.overrideWithValue(ai),
        ]);
    await tester.tap(find.byKey(const Key('bill.ai')));
    await tester.pumpAndSettle();
    return (repo, ai);
  }

  testWidgets('reading a bill photo prefills the vendor, number, date and lines', (tester) async {
    final (repo, ai) = await pumpBill(tester, _bill());
    expect(ai.last('draft')[0], 'bill');
    expect((ai.last('draft')[2] as Map)['file'], {'mime': 'image/jpeg', 'base64': 'AQID'});
    expect(tester.widget<TextField>(find.byKey(const Key('bill.no'))).controller!.text, 'B-77');
    expect(tester.widget<TextField>(find.byKey(const Key('bill.desc.1'))).controller!.text, 'Laminate');
    await tester.ensureVisible(find.byKey(const Key('bill.save')));
    await tester.tap(find.byKey(const Key('bill.save')));
    await tester.pumpAndSettle();
    final p = repo.calls['recordPurchaseBill']!.last.first as Map<String, dynamic>;
    expect(p['vendor_id'], 'v1');
    expect(p['bill_no'], 'B-77');
    expect(p['bill_date'], '2026-11-30');
    expect((p['lines'] as List).length, 2);
    expect((p['photo_paths'] as List).length, 1, reason: 'the read photo is kept as the bill photo');
  });

  testWidgets('an unmatched vendor is left for the person to pick, with the GSTIN shown', (tester) async {
    await pumpBill(tester, _bill(vendorId: null));
    expect(find.textContaining('27AAPFU0939F1ZV'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('bill.save'))).onPressed, isNull);
  });

  testWidgets('a material request draft adds matched lines and holds unmatched ones until an item is picked', (tester) async {
    final repo = FakeMaterialsRepository();
    final ai = FakeAiRepository();
    ai.results['draft'] = () => Future.value(<String, dynamic>{
          'lines': [
            {'item_id': 'cem', 'name': 'Cement OPC 53', 'qty': 12, 'unit': 'bag'},
            {'item_id': null, 'name': 'Edge band 2mm', 'qty': 50, 'unit': 'm'},
          ],
        });
    await pumpRouted(tester,
        initial: '/r',
        size: const Size(800, 2000),
        routes: [GoRoute(path: '/r', builder: (_, _) => const RequestEditPage(projectId: 'p1')), stubRoute('/materials/requests/:id')],
        overrides: [
          ...signedInOverrides(permissions: const {'materials.request'}),
          materialsRepositoryProvider.overrideWithValue(repo),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
          pickersProvider.overrideWithValue(_Pickers()),
          aiRepositoryProvider.overrideWithValue(ai),
        ]);
    await tester.tap(find.byKey(const Key('request.ai')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reqai.text')), '12 bags cement and 50 m edge band');
    await tester.pump();
    await tester.tap(find.byKey(const Key('reqai.go')));
    await tester.pumpAndSettle();
    expect(ai.last('draft'), ['material', 'f1', {'project_id': 'p1', 'text': '12 bags cement and 50 m edge band'}]);
    expect(tester.widget<TextField>(find.byKey(const Key('line.qty.0'))).controller!.text, '12');
    expect(find.text('Not in catalogue: Edge band 2mm'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('request.submit'))).onPressed, isNull);

    await tester.tap(find.byKey(const Key('request.unmatched.pick.0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick.item.tmt')));
    await tester.pumpAndSettle();
    expect(find.text('Not in catalogue: Edge band 2mm'), findsNothing);
    expect(tester.widget<TextField>(find.byKey(const Key('line.qty.1'))).controller!.text, '50');
    expect(tester.widget<FilledButton>(find.byKey(const Key('request.submit'))).onPressed, isNotNull);
  });
}
