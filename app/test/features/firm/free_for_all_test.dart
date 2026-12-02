import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/auth/data/auth_repository.dart';
import 'package:ipmapp/features/auth/ui/sign_up_page.dart';
import 'package:ipmapp/l10n/app_localizations_en.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

// Stage 9 (owner decision): IPMAPP is free for every firm, so nothing a new firm sees promises or mentions a trial.
void main() {
  testWidgets('sign-up says IPMAPP is free, with no trial', (tester) async {
    await pumpRouted(tester,
        initial: '/sign-up',
        routes: [GoRoute(path: '/sign-up', builder: (_, _) => const SignUpPage()), stubRoute('/check-email'), stubRoute('/sign-in')],
        overrides: [authRepositoryProvider.overrideWithValue(FakeAuthRepository())]);
    expect(find.textContaining('trial'), findsNothing);
    expect(find.textContaining('Free for every firm'), findsOneWidget);
  });

  test('creating a firm mentions no trial', () {
    final l10n = AppLocalizationsEn();
    expect(l10n.createFirmBody.toLowerCase(), isNot(contains('trial')));
    expect(l10n.actionCreateFirmAndTrial.toLowerCase(), isNot(contains('trial')));
  });
}
