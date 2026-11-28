import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/team/data/team_repository.dart';
import 'package:ipmapp/features/team/ui/role_permissions_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_team_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('flipping a switch saves the override; admin column is locked on', (tester) async {
    final team = FakeTeamRepository();
    await pumpRouted(
      tester,
      initial: '/',
      size: const Size(1600, 1000),
      routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold(body: RolePermissionsPage(firmId: 'f1')))],
      overrides: [teamRepositoryProvider.overrideWithValue(team)],
    );

    final seMoney = find.byKey(const Key('perm.site_engineer.money.view'));
    expect(tester.widget<Switch>(seMoney).value, isFalse, reason: 'default off for site engineer');
    await tester.tap(seMoney);
    await tester.pumpAndSettle();
    expect(team.calls['setPermission']!.single, ['f1', AppRole.siteEngineer, 'money.view', true]);

    final adminSwitch = tester.widget<Switch>(find.byKey(const Key('perm.admin.money.view')));
    expect(adminSwitch.value, isTrue);
    expect(adminSwitch.onChanged, isNull);
  });
}
