import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/auth/data/auth_repository.dart';
import 'package:ipmapp/features/auth/ui/sign_up_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeAuthRepository auth;

  setUp(() => auth = FakeAuthRepository());

  Future<void> pumpSignUp(WidgetTester tester) => pumpRouted(
        tester,
        initial: '/sign-up',
        routes: [
          GoRoute(path: '/sign-up', builder: (_, _) => const SignUpPage()),
          stubRoute('/check-email'),
          stubRoute('/sign-in'),
        ],
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
      );

  Finder field(String key) => find.byKey(Key('signup.$key'));

  FilledButton submitButton(WidgetTester tester) => tester.widget<FilledButton>(field('submit'));

  Future<void> fillValid(WidgetTester tester) async {
    await tester.enterText(field('fullName'), 'Asha Mehta');
    await tester.enterText(field('firmName'), 'Mehta Interiors');
    await tester.enterText(field('email'), 'asha@mehta.in');
    await tester.enterText(field('phone'), '98765 43210');
    await tester.enterText(field('password'), 'secret123');
    await tester.enterText(field('confirm'), 'secret123');
    await tester.pump();
  }

  testWidgets('submit is disabled while the form is empty', (tester) async {
    await pumpSignUp(tester);
    expect(submitButton(tester).onPressed, isNull);
  });

  testWidgets('invalid GSTIN shows the GSTIN message; empty GSTIN is allowed', (tester) async {
    await pumpSignUp(tester);
    await fillValid(tester);
    expect(submitButton(tester).onPressed, isNotNull, reason: 'empty GSTIN is fine');

    await tester.enterText(field('gstin'), '07AAACH7409R1ZZ');
    await tester.pump();
    expect(find.text('That GSTIN is not valid. Check the 15 characters.'), findsOneWidget);
    expect(submitButton(tester).onPressed, isNull);
  });

  testWidgets('password rules: at least 8 characters, and must match', (tester) async {
    await pumpSignUp(tester);
    await fillValid(tester);
    await tester.enterText(field('password'), 'short');
    await tester.pump();
    expect(find.text('Use at least 8 characters.'), findsOneWidget);

    await tester.enterText(field('password'), 'secret123');
    await tester.enterText(field('confirm'), 'secret124');
    await tester.pump();
    expect(find.text("Passwords don't match."), findsOneWidget);
    expect(submitButton(tester).onPressed, isNull);
  });

  testWidgets('valid form signs up once with a normalised phone and goes to check-email', (tester) async {
    await pumpSignUp(tester);
    await fillValid(tester);
    await tester.enterText(field('gstin'), '27aapfu0939f1zv');
    await tester.pump();

    await tester.ensureVisible(field('submit'));
    await tester.tap(field('submit'));
    await tester.pumpAndSettle();

    expect(auth.count('signUpWithEmail'), 1);
    expect(auth.calls['signUpWithEmail']!.single,
        ['Asha Mehta', 'Mehta Interiors', 'asha@mehta.in', '+919876543210', '27AAPFU0939F1ZV', 'secret123']);
    expect(find.text('route:/check-email'), findsOneWidget);
  });
}
