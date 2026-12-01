import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:ipmapp/features/projects/ui/tabs/comments_tab.dart';
import 'package:ipmapp/features/projects/ui/tabs/files_tab.dart';
import 'package:ipmapp/features/projects/ui/tabs/project_settings_tab.dart';
import 'package:ipmapp/features/projects/ui/tabs/project_team_tab.dart';
import 'package:ipmapp/features/team/data/team_repository.dart';
import 'package:ipmapp/features/team/state/team_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_projects_repository.dart';
import '../../helpers/pump_app.dart';

class FakePickers extends Pickers {
  FakePickers(this.doc);

  final PickedFile doc;

  @override
  Future<PickedFile?> document() async => doc;
}

void main() {
  late FakeProjectsRepository repo;

  setUp(() => repo = FakeProjectsRepository());

  Future<void> pumpTab(WidgetTester tester, Widget tab, {Pickers? pickers}) => pumpRouted(
        tester,
        initial: '/',
        size: const Size(900, 1600),
        routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: tab))],
        overrides: [
          projectsRepositoryProvider.overrideWithValue(repo),
          if (pickers != null) pickersProvider.overrideWithValue(pickers),
          membersProvider.overrideWith((ref, firmId) async => const [
                Member(userId: 'u1', fullName: 'Asha Admin', roles: [AppRole.admin]),
                Member(userId: 'u2', fullName: 'Sunil Site', roles: [AppRole.siteEngineer]),
                Member(userId: 'u3', fullName: 'Ravi Contractor', roles: [AppRole.contractor]),
              ]),
        ],
      );

  testWidgets('files over 20 MB are refused before uploading', (tester) async {
    final big = PickedFile(name: 'drawing.pdf', bytes: Uint8List(25 * 1024 * 1024), mime: 'application/pdf');
    await pumpTab(tester, FilesTab(project: fakeDetail()), pickers: FakePickers(big));
    await tester.tap(find.byKey(const Key('files.upload')));
    await tester.pumpAndSettle();
    expect(find.text('Files must be 20 MB or smaller.'), findsOneWidget);
    expect(repo.count('uploadFile'), 0);
  });

  testWidgets('a comment is posted', (tester) async {
    await pumpTab(tester, CommentsTab(project: fakeDetail()));
    await tester.enterText(find.byKey(const Key('comments.input')), 'Tiles arrive Monday');
    await tester.pump();
    await tester.tap(find.byKey(const Key('comments.send')));
    await tester.pumpAndSettle();
    expect(repo.calls['addComment']!.single, ['p1', 'Tiles arrive Monday', false]);
  });

  testWidgets('adding a firm member to the project keeps the existing ones', (tester) async {
    await pumpTab(tester, ProjectTeamTab(project: fakeDetail()));
    await tester.tap(find.byKey(const Key('team.add.u3')));
    await tester.pumpAndSettle();
    expect(repo.calls['setProjectMembers']!.single, ['p1', ['u1', 'u2', 'u3']]);
  });

  testWidgets('archiving asks first; cancel changes nothing', (tester) async {
    await pumpTab(tester, ProjectSettingsTab(project: fakeDetail()));
    await tester.ensureVisible(find.byKey(const Key('settings.status.archived')));
    await tester.tap(find.byKey(const Key('settings.status.archived')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings.cancel')));
    await tester.pumpAndSettle();
    expect(repo.count('setProjectStatus'), 0);
  });

  testWidgets('reactivating at the limit is explained', (tester) async {
    repo.throwOn['setProjectStatus'] = const AppException(AppErrorCode.projectLimitReached);
    await pumpTab(tester, ProjectSettingsTab(project: fakeDetail(status: ProjectStatus.archived)));
    await tester.ensureVisible(find.byKey(const Key('settings.status.active')));
    await tester.tap(find.byKey(const Key('settings.status.active')));
    await tester.pumpAndSettle();
    expect(find.text("Your plan's active-project limit is reached. Finish or archive a project, or upgrade."), findsOneWidget);
  });
}
