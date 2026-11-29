import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:ipmapp/features/projects/ui/projects_list_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeProjectsRepository repo;

  setUp(() {
    repo = FakeProjectsRepository()
      ..projects = [
        fakeSummary('p1', 'Sharma Residence', health: Health.red),
        fakeSummary('p2', 'Kapoor Office'),
        fakeSummary('p3', 'Old Villa', status: ProjectStatus.completed),
      ];
  });

  Future<void> pumpList(WidgetTester tester, {Set<String> permissions = const {'projects.create'}}) => pumpRouted(
        tester,
        initial: '/projects',
        routes: [
          GoRoute(path: '/projects', builder: (_, _) => const Scaffold(body: ProjectsListPage())),
          stubRoute('/projects/new'),
          stubRoute('/projects/:id'),
        ],
        overrides: [
          projectsRepositoryProvider.overrideWithValue(repo),
          ...signedInOverrides(permissions: permissions),
        ],
      );

  testWidgets('shows active projects by default; filters to completed', (tester) async {
    await pumpList(tester);
    expect(find.byKey(const Key('project.p1')), findsOneWidget);
    expect(find.byKey(const Key('project.p2')), findsOneWidget);
    expect(find.byKey(const Key('project.p3')), findsNothing);
    expect(find.text('Projects 2 / 5'), findsOneWidget);

    await tester.tap(find.byKey(const Key('projects.filter.completed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project.p3')), findsOneWidget);
    expect(find.byKey(const Key('project.p1')), findsNothing);
  });

  testWidgets('New project shown with projects.create', (tester) async {
    await pumpList(tester);
    expect(find.byKey(const Key('projects.new')), findsOneWidget);
  });

  testWidgets('New project hidden without projects.create', (tester) async {
    await pumpList(tester, permissions: const {});
    expect(find.byKey(const Key('projects.new')), findsNothing);
  });
}
