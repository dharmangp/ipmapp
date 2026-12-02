import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/ai/data/ai_repository.dart';
import 'package:ipmapp/features/ai/ui/ai_project_setup_page.dart';
import 'package:ipmapp/features/owner_console/data/owner_console_repository.dart';
import 'package:ipmapp/features/owner_console/ui/owner_firms_page.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_ai_repository.dart';
import '../../helpers/fake_owner_console_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

Map<String, dynamic> _draft() => {
      'template_id': 't1',
      'skip_codes': ['5'],
      'days': {'2': 4},
      'add': [
        {'phase_no': 2, 'name': 'Wallpaper', 'days': 2},
      ],
      'budget': [
        {'cost_head_id': 'h1', 'amount_paise': 1500000},
      ],
      'notes': 'Kitchen first',
      'activities': [
        {'code': '1', 'name': 'Site survey', 'phase_no': 1, 'phase_name': 'Design', 'optional': false, 'default_days': 2},
        {'code': '2', 'name': 'Carpentry', 'phase_no': 2, 'phase_name': 'Execution', 'optional': false, 'default_days': 10},
        {'code': '5', 'name': 'False ceiling', 'phase_no': 2, 'phase_name': 'Execution', 'optional': true, 'default_days': 5},
      ],
      'cost_heads': [
        {'id': 'h1', 'name': 'Material'},
      ],
    };

Future<FakeAiRepository> _pump(WidgetTester tester, {Set<String> perms = const {'projects.create', 'budgets.manage'}}) async {
  final repo = FakeAiRepository();
  repo.results['draft'] = () => Future.value(_draft());
  repo.results['createProjectFromProposal'] = () => Future.value('p9');
  await pumpRouted(tester,
      initial: '/projects/new/ai',
      size: const Size(800, 2400),
      routes: [
        GoRoute(path: '/projects/new/ai', builder: (_, _) => const Scaffold(body: AiProjectSetupPage())),
        stubRoute('/projects/:id'),
      ],
      overrides: [
        ...signedInOverrides(permissions: perms),
        aiRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
      ]);
  return repo;
}

Future<void> _propose(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('cp.name')), 'AI House');
  await tester.enterText(find.byKey(const Key('cp.start')), '2026-12-07');
  await tester.enterText(find.byKey(const Key('ai.brief')), '3BHK, 1400 sqft, modular kitchen, budget 18 lakh');
  await tester.pump();
  await tester.ensureVisible(find.byKey(const Key('cp.submit')));
  await tester.tap(find.byKey(const Key('cp.submit')));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('ai.save')));
  await tester.tap(find.byKey(const Key('ai.save')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the brief is sent and the proposal shows skipped, changed and added activities', (tester) async {
    final repo = await _pump(tester);
    await _propose(tester);
    expect(repo.last('draft'), ['project_setup', 'f1', {'brief': '3BHK, 1400 sqft, modular kitchen, budget 18 lakh'}]);
    expect(tester.widget<Checkbox>(find.byKey(const Key('ai.act.5'))).value, isFalse);
    expect(tester.widget<Checkbox>(find.byKey(const Key('ai.act.2'))).value, isTrue);
    expect(tester.widget<Checkbox>(find.byKey(const Key('ai.act.2'))).onChanged, isNull, reason: 'only optional work can be skipped');
    expect(tester.widget<TextField>(find.byKey(const Key('ai.days.2'))).controller!.text, '4');
    expect(find.text('Wallpaper'), findsOneWidget);
    expect(find.text('Kitchen first'), findsOneWidget);
  });

  testWidgets('editing the proposal changes what is saved, then the project opens', (tester) async {
    final repo = await _pump(tester);
    await _propose(tester);
    await tester.tap(find.byKey(const Key('ai.act.5')));
    await tester.enterText(find.byKey(const Key('ai.days.1')), '3');
    await tester.tap(find.byKey(const Key('ai.add.remove.0')));
    await tester.enterText(find.byKey(const Key('ai.budget.h1')), '20,000');
    await tester.pump();
    await _save(tester);
    final call = repo.last('createProjectFromProposal');
    expect(call[0], 'f1');
    expect(call[1], 'AI House');
    expect((call[2] as ProjectDetails).toJson()['start_date'], '2026-12-07');
    expect(call[3], {
      'template_id': 't1',
      'skip_codes': <String>[],
      'days': {'1': 3, '2': 4},
      'add': <Map<String, dynamic>>[],
      'budget': [
        {'cost_head_id': 'h1', 'amount_paise': 2000000},
      ],
    });
    expect(find.text('route:/projects/p9?tab=plan'), findsOneWidget);
  });

  testWidgets('without budgets.manage the budget is neither shown nor saved', (tester) async {
    final repo = await _pump(tester, perms: const {'projects.create'});
    await _propose(tester);
    expect(find.byKey(const Key('ai.budget.h1')), findsNothing);
    await _save(tester);
    expect((repo.last('createProjectFromProposal')[3] as Map).containsKey('budget'), isFalse);
  });

  testWidgets('the monthly limit is explained', (tester) async {
    final repo = await _pump(tester);
    repo.failNext['draft'] = const AppException(AppErrorCode.aiLimitReached);
    await _propose(tester);
    expect(find.text("Your firm has used this month's AI requests."), findsOneWidget);
    expect(find.byKey(const Key('ai.save')), findsNothing);
  });

  testWidgets('the owner sees AI use per firm and sets a plan limit', (tester) async {
    final repo = FakeOwnerConsoleRepository();
    repo.firms = [for (final f in repo.firms) f.id == 'f1' ? f.copyWithAi(12) : f];
    await pumpRouted(tester,
        initial: '/',
        size: const Size(1600, 1000),
        routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold(body: OwnerFirmsPage())), stubRoute('/owner/firms/:id')],
        overrides: [ownerConsoleRepositoryProvider.overrideWithValue(repo)]);
    expect(tester.widget<Text>(find.byKey(const Key('owner.ai.f1'))).data, '12');
    await tester.tap(find.byKey(const Key('owner.aiLimits')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('owner.aiLimit.starter'))).controller!.text, '100');
    await tester.enterText(find.byKey(const Key('owner.aiLimit.starter')), '150');
    await tester.tap(find.byKey(const Key('owner.aiLimit.save')));
    await tester.pumpAndSettle();
    expect(repo.calls['setPlanAiLimit'], [
      ['starter', 150],
    ]);
  });
}
