import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/ui/project_detail_page.dart';
import 'package:ipmapp/features/team/state/team_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('the highlighted tab follows the URL when it changes', (tester) async {
    final repo = FakeProjectsRepository();
    final router = await pumpRouted(
      tester,
      initial: '/projects/p1?tab=comments',
      size: const Size(1200, 900),
      routes: [
        GoRoute(
          path: '/projects/:id',
          builder: (_, s) => Scaffold(
            body: ProjectDetailPage(
              projectId: s.pathParameters['id']!,
              tab: ProjectDetailPage.tabFrom(s.uri.queryParameters['tab']),
            ),
          ),
        ),
      ],
      overrides: [
        projectsRepositoryProvider.overrideWithValue(repo),
        membersProvider.overrideWith((ref, firmId) async => const []),
      ],
    );
    int selected() => DefaultTabController.of(tester.element(find.byKey(const Key('tab.plan')))).index;
    expect(selected(), ProjectTab.comments.index);

    router.go('/projects/p1?tab=team');
    await tester.pumpAndSettle();
    expect(selected(), ProjectTab.team.index);
  });

  testWidgets('people without money access do not get the Variations tab', (tester) async {
    final repo = FakeProjectsRepository()..detail = fakeDetail(canManage: false, canViewMoney: false);
    await pumpRouted(
      tester,
      initial: '/projects/p1?tab=plan',
      size: const Size(1200, 900),
      routes: [
        GoRoute(
          path: '/projects/:id',
          builder: (_, s) => Scaffold(body: ProjectDetailPage(projectId: s.pathParameters['id']!)),
        ),
      ],
      overrides: [projectsRepositoryProvider.overrideWithValue(repo)],
    );
    expect(find.byKey(const Key('tab.variations')), findsNothing);
    expect(find.byKey(const Key('tab.snags')), findsOneWidget);
  });
}
