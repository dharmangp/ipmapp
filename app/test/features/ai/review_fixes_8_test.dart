import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/accounts/data/accounts_repository.dart';
import 'package:ipmapp/features/accounts/models/accounts.dart';
import 'package:ipmapp/features/accounts/ui/bill_sheet.dart';
import 'package:ipmapp/features/ai/data/ai_repository.dart';
import 'package:ipmapp/features/ai/models/ai.dart';
import 'package:ipmapp/features/ai/ui/ai_project_setup_page.dart';
import 'package:ipmapp/features/ai/ui/ask_page.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/materials/ui/request_edit_page.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_accounts_repository.dart';
import '../../helpers/fake_ai_repository.dart';
import '../../helpers/fake_materials_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

class _Pickers extends Pickers {
  @override
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async =>
      [PickedFile(name: 'bill.jpg', bytes: Uint8List.fromList([1, 2, 3]), mime: 'image/jpeg')];
}

void main() {
  testWidgets('I3: a long earlier answer is clipped in the history sent with the next question', (tester) async {
    final repo = FakeAiRepository();
    repo.results['aiUsageMonth'] = () => Future.value(const AiUsage(used: 1, limit: 100));
    repo.results['draft'] = () => Future.value(<String, dynamic>{'answer': 'a' * 6000});
    await pumpRouted(tester,
        initial: '/ask',
        routes: [GoRoute(path: '/ask', builder: (_, _) => const Scaffold(body: AskPage()))],
        overrides: [...signedInOverrides(), aiRepositoryProvider.overrideWithValue(repo)]);
    for (final q in ['List every open snag', 'And the issues?']) {
      await tester.enterText(find.byKey(const Key('ask.input')), q);
      await tester.pump();
      await tester.tap(find.byKey(const Key('ask.send')));
      await tester.pumpAndSettle();
    }
    final history = (repo.last('draft')[2] as Map)['history'] as List;
    expect(((history[1] as Map)['text'] as String).length, lessThanOrEqualTo(4000));
  });

  testWidgets('I4: after proposing, the project form is locked until the brief is edited again', (tester) async {
    final repo = FakeAiRepository();
    repo.results['draft'] = () => Future.value(<String, dynamic>{
          'template_id': 't1', 'skip_codes': <String>[], 'days': <String, int>{}, 'add': <Map>[], 'budget': <Map>[], 'notes': '',
          'activities': [
            {'code': '1', 'name': 'Site survey', 'phase_no': 1, 'phase_name': 'Design', 'optional': false, 'default_days': 2},
          ],
          'cost_heads': <Map>[],
        });
    await pumpRouted(tester,
        initial: '/new',
        size: const Size(800, 2400),
        routes: [GoRoute(path: '/new', builder: (_, _) => const Scaffold(body: AiProjectSetupPage())), stubRoute('/projects/:id')],
        overrides: [
          ...signedInOverrides(permissions: const {'projects.create'}),
          aiRepositoryProvider.overrideWithValue(repo),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        ]);
    await tester.enterText(find.byKey(const Key('cp.name')), 'AI House');
    await tester.enterText(find.byKey(const Key('cp.start')), '2026-12-07');
    await tester.enterText(find.byKey(const Key('ai.brief')), '3BHK, 1400 sqft, budget 18 lakh');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('cp.submit')));
    await tester.tap(find.byKey(const Key('cp.submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cp.name')), findsNothing, reason: 'what will be saved is shown, not an editable form');
    expect(find.text('AI House'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai.editBrief')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cp.name')), findsOneWidget);
    expect(find.byKey(const Key('ai.save')), findsNothing);
  });

  testWidgets('I5: a bill being read cannot be read again or saved until the draft arrives', (tester) async {
    final pending = Completer<Map<String, dynamic>>();
    final repo = FakeAccountsRepository();
    repo.results['listCostHeads'] = () async => const [CostHead(id: 'h1', name: 'Material', systemKey: 'material')];
    repo.results['listVendors'] = () async => const [VendorRow(id: 'v1', name: 'Shree Traders')];
    final ai = FakeAiRepository();
    ai.results['draft'] = () => pending.future;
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
    await tester.pump();
    await tester.pump();
    expect(tester.widget<TextButton>(find.byKey(const Key('bill.ai'))).onPressed, isNull);
    expect(find.byKey(const Key('bill.ai.reading')), findsOneWidget);
    expect(ai.count('draft'), 1);
    pending.complete(<String, dynamic>{'bill_no': 'B-1', 'lines': <Map>[]});
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(find.byKey(const Key('bill.ai'))).onPressed, isNotNull);
  });

  testWidgets('I5: material lines being drafted cannot be drafted twice', (tester) async {
    final pending = Completer<Map<String, dynamic>>();
    final ai = FakeAiRepository();
    ai.results['draft'] = () => pending.future;
    await pumpRouted(tester,
        initial: '/r',
        size: const Size(800, 2000),
        routes: [GoRoute(path: '/r', builder: (_, _) => const RequestEditPage(projectId: 'p1')), stubRoute('/materials/requests/:id')],
        overrides: [
          ...signedInOverrides(permissions: const {'materials.request'}),
          materialsRepositoryProvider.overrideWithValue(FakeMaterialsRepository()),
          projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
          pickersProvider.overrideWithValue(_Pickers()),
          aiRepositoryProvider.overrideWithValue(ai),
        ]);
    await tester.tap(find.byKey(const Key('request.ai')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reqai.text')), '12 bags cement');
    await tester.pump();
    await tester.tap(find.byKey(const Key('reqai.go')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<TextButton>(find.byKey(const Key('request.ai'))).onPressed, isNull);
    expect(tester.widget<FilledButton>(find.byKey(const Key('request.submit'))).onPressed, isNull);
    pending.complete(<String, dynamic>{
      'lines': [
        {'item_id': 'cem', 'name': 'Cement OPC 53', 'qty': 12, 'unit': 'bag'},
      ],
    });
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(find.byKey(const Key('request.ai'))).onPressed, isNotNull);
  });
}
