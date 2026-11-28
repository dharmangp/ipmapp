import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/auth/data/auth_repository.dart';
import 'package:ipmapp/features/auth/ui/sign_in_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeAuthRepository auth;

  setUp(() => auth = FakeAuthRepository());

  Future<void> pumpSignIn(WidgetTester tester) => pumpRouted(
        tester,
        initial: '/sign-in',
        routes: [
          GoRoute(path: '/sign-in', builder: (_, _) => const SignInPage()),
          stubRoute('/otp'),
          stubRoute('/sign-up'),
          stubRoute('/forgot-password'),
        ],
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
      );

  testWidgets('mobile OTP tab sends the code to the normalised number', (tester) async {
    await pumpSignIn(tester);
    await tester.tap(find.text('Mobile OTP'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('signin.phone')), '98765 43210');
    await tester.tap(find.byKey(const Key('signin.sendOtp')));
    await tester.pumpAndSettle();

    expect(auth.calls['sendPhoneOtp']!.single, ['+919876543210']);
    expect(find.text('route:/otp?phone=%2B919876543210'), findsOneWidget);
  });

  testWidgets('a number that is not an Indian mobile is rejected before sending', (tester) async {
    await pumpSignIn(tester);
    await tester.tap(find.text('Mobile OTP'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('signin.phone')), '12345');
    await tester.tap(find.byKey(const Key('signin.sendOtp')));
    await tester.pumpAndSettle();

    expect(auth.count('sendPhoneOtp'), 0);
    expect(find.text('Enter a 10-digit Indian mobile number.'), findsOneWidget);
  });

  testWidgets('email tab signs in with trimmed email', (tester) async {
    await pumpSignIn(tester);
    await tester.enterText(find.byKey(const Key('signin.email')), ' asha@mehta.in ');
    await tester.enterText(find.byKey(const Key('signin.password')), 'secret123');
    await tester.tap(find.byKey(const Key('signin.submitEmail')));
    await tester.pumpAndSettle();

    expect(auth.calls['signInWithEmail']!.single, ['asha@mehta.in', 'secret123']);
  });
}
