import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/team/data/team_repository.dart';
import 'package:ipmapp/features/team/ui/edit_roles_sheet.dart';
import 'package:ipmapp/features/team/ui/invite_member_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_team_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeTeamRepository team;

  setUp(() => team = FakeTeamRepository());

  Future<void> pumpSheet(WidgetTester tester, Widget sheet) => pumpRouted(
        tester,
        initial: '/',
        routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: SingleChildScrollView(child: sheet)))],
        overrides: [teamRepositoryProvider.overrideWithValue(team)],
      );

  FilledButton submit(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(const Key('invite.submit')));

  testWidgets('submit stays disabled without a contact or without a role', (tester) async {
    await pumpSheet(tester, const InviteMemberSheet(firmId: 'f1'));
    expect(submit(tester).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('invite.phone')), '98765 43210');
    await tester.pump();
    expect(submit(tester).onPressed, isNull, reason: 'no role yet');

    await tester.enterText(find.byKey(const Key('invite.phone')), '');
    await tester.tap(find.byKey(const Key('invite.role.contractor')));
    await tester.pump();
    expect(submit(tester).onPressed, isNull, reason: 'no contact');
  });

  testWidgets('invites by normalised phone with the chosen role', (tester) async {
    await pumpSheet(tester, const InviteMemberSheet(firmId: 'f1'));
    await tester.enterText(find.byKey(const Key('invite.phone')), '98765 43210');
    await tester.tap(find.byKey(const Key('invite.role.contractor')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('invite.submit')));
    await tester.pumpAndSettle();

    expect(team.calls['invite']!.single, ['f1', null, '+919876543210', [AppRole.contractor]]);
  });

  testWidgets('only admins see the Admin role', (tester) async {
    await pumpSheet(tester, const InviteMemberSheet(firmId: 'f1', canGrantAdmin: false));
    expect(find.byKey(const Key('invite.role.admin')), findsNothing);
    expect(find.byKey(const Key('invite.role.site_engineer')), findsOneWidget);

    const member = Member(userId: 'u2', fullName: 'Sunil', email: null, phone: null, roles: [AppRole.siteEngineer]);
    await pumpSheet(tester, const EditRolesSheet(firmId: 'f1', member: member, canGrantAdmin: false));
    expect(find.byKey(const Key('editRoles.role.admin')), findsNothing);
  });

  testWidgets('seat limit error is explained', (tester) async {
    team.throwOnNext = const AppException(AppErrorCode.coreSeatLimitReached);
    await pumpSheet(tester, const InviteMemberSheet(firmId: 'f1'));
    await tester.enterText(find.byKey(const Key('invite.email')), 'new@x.in');
    await tester.tap(find.byKey(const Key('invite.role.site_engineer')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('invite.submit')));
    await tester.pumpAndSettle();

    expect(find.text("Your plan's core-user limit is reached. Add a seat or upgrade."), findsOneWidget);
  });

  testWidgets('edit roles explains the last-admin rule', (tester) async {
    team.throwOnNext = const AppException(AppErrorCode.lastAdmin);
    const member = Member(userId: 'u1', fullName: 'Asha', email: 'a@x.in', phone: null, roles: [AppRole.admin]);
    await pumpSheet(tester, const EditRolesSheet(firmId: 'f1', member: member));
    await tester.tap(find.byKey(const Key('editRoles.role.admin')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('editRoles.role.project_manager')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('editRoles.save')));
    await tester.pumpAndSettle();

    expect(team.calls['updateRoles']!.single, ['f1', 'u1', [AppRole.projectManager]]);
    expect(find.text('A firm needs at least one admin.'), findsOneWidget);
  });
}
