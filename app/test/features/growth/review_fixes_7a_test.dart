import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/layout/app_shell.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/portal/data/portal_repository.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/project_items.dart';
import 'package:ipmapp/features/projects/ui/tabs/comments_tab.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_portal_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('a client-only member has no Team in the navigation', (tester) async {
    final portal = FakePortalRepository()..results['portalProjects'] = () => Future.value(const []);
    await pumpRouted(tester,
        initial: '/',
        routes: [
          ShellRoute(
            builder: (_, s, child) => AppShell(location: s.uri.path, child: child),
            routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
          ),
        ],
        overrides: [
          ...signedInOverrides(roles: const [AppRole.client], permissions: const {}),
          portalRepositoryProvider.overrideWithValue(portal),
        ]);
    expect(find.text('Team'), findsNothing);
  });

  testWidgets('a firm comment is internal unless marked visible to the client', (tester) async {
    final repo = FakeProjectsRepository()
      ..comments = [
        ProjectComment(id: 'c1', authorId: 'u1', body: 'Painter on Monday', createdAt: DateTime(2026, 12, 1), clientVisible: true),
      ];
    await pumpRouted(tester,
        initial: '/',
        routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: CommentsTab(project: fakeDetail())))],
        overrides: [
          ...signedInOverrides(),
          projectsRepositoryProvider.overrideWithValue(repo),
        ]);
    expect(find.textContaining('Client can see this'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('comments.input')), 'Chase the 2nd bill');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('comments.send')));
    await tester.pumpAndSettle();
    expect(repo.calls['addComment']!.last, ['p1', 'Chase the 2nd bill', false]);
    await tester.tap(find.byKey(const Key('comments.clientVisible')));
    await tester.enterText(find.byKey(const Key('comments.input')), 'Tiles arrive Friday');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('comments.send')));
    await tester.pumpAndSettle();
    expect(repo.calls['addComment']!.last, ['p1', 'Tiles arrive Friday', true]);
  });
}
