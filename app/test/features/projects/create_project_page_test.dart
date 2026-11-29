import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/ui/create_project_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeProjectsRepository repo;

  setUp(() => repo = FakeProjectsRepository());

  Future<void> pumpCreate(WidgetTester tester) => pumpRouted(
        tester,
        initial: '/projects/new',
        size: const Size(800, 2000),
        routes: [
          GoRoute(path: '/projects/new', builder: (_, _) => const Scaffold(body: CreateProjectPage())),
          stubRoute('/projects/:id'),
        ],
        overrides: [projectsRepositoryProvider.overrideWithValue(repo), ...signedInOverrides()],
      );

  Finder field(String k) => find.byKey(Key('cp.$k'));
  FilledButton submit(WidgetTester tester) => tester.widget<FilledButton>(field('submit'));

  testWidgets('submit needs a name and a start date', (tester) async {
    await pumpCreate(tester);
    expect(submit(tester).onPressed, isNull);
    await tester.enterText(field('name'), 'Sharma Residence');
    await tester.pump();
    expect(submit(tester).onPressed, isNull, reason: 'no start date yet');
    await tester.enterText(field('start'), '2026-12-01');
    await tester.pump();
    expect(submit(tester).onPressed, isNotNull);
  });

  testWidgets('creates with budget in paise and the chosen type, then opens the plan', (tester) async {
    await pumpCreate(tester);
    await tester.enterText(field('name'), 'Sharma Residence');
    await tester.enterText(field('start'), '2026-12-01');
    await tester.enterText(field('budget'), '18,20,000');
    await tester.tap(field('type.commercial'));
    await tester.pump();
    await tester.ensureVisible(field('submit'));
    await tester.tap(field('submit'));
    await tester.pumpAndSettle();

    final call = repo.calls['createProject']!.single;
    final details = call[2] as Map<String, dynamic>;
    expect(call[1], 'Sharma Residence');
    expect(details['budget_paise'], 182000000);
    expect(details['type'], 'commercial');
    expect(details['start_date'], '2026-12-01');
    expect(call[3], 't1', reason: 'default template pre-selected');
    expect(find.text('route:/projects/new-id?tab=plan'), findsOneWidget);
  });

  testWidgets('a target before the start is explained and blocks submit', (tester) async {
    await pumpCreate(tester);
    await tester.enterText(field('name'), 'Sharma Residence');
    await tester.enterText(field('start'), '2026-12-01');
    await tester.enterText(field('target'), '2026-11-30');
    await tester.pump();
    expect(find.text("Check the dates: the end can't be before the start."), findsOneWidget);
    expect(submit(tester).onPressed, isNull);
  });

  testWidgets('the project limit is explained', (tester) async {
    repo.throwOn['createProject'] = const AppException(AppErrorCode.projectLimitReached);
    await pumpCreate(tester);
    await tester.enterText(field('name'), 'Sharma Residence');
    await tester.enterText(field('start'), '2026-12-01');
    await tester.pump();
    await tester.ensureVisible(field('submit'));
    await tester.tap(field('submit'));
    await tester.pumpAndSettle();
    expect(find.text("Your plan's active-project limit is reached. Finish or archive a project, or upgrade."), findsOneWidget);
  });
}
