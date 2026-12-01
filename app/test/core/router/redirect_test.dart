import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/router/redirect.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/firm/models/firm.dart';
import 'package:ipmapp/features/firm/state/session_snapshot.dart';

FirmSummary firm(String id) => FirmSummary(id: id, name: 'Firm $id', roles: const [AppRole.admin]);

SessionSnapshot signedIn({List<String> firms = const ['a'], String? active = 'a', bool admin = false}) =>
    SessionSnapshot(
      loading: false,
      signedIn: true,
      isPlatformAdmin: admin,
      firms: firms.map(firm).toList(),
      activeFirmId: active,
    );

void main() {
  test('0. a shared invoice link opens for anyone, even while loading', () {
    expect(resolveRedirect(SessionSnapshot.signedOut(), '/i/abc'), isNull);
    expect(resolveRedirect(SessionSnapshot.loading(), '/i/abc'), isNull);
  });

  test('1. loading goes to splash, and stays there', () {
    expect(resolveRedirect(SessionSnapshot.loading(), '/'), '/splash');
    expect(resolveRedirect(SessionSnapshot.loading(), '/splash'), isNull);
  });

  test('1b. a failed load also waits on splash (it offers retry)', () {
    final failed = signedIn().copyWith(loadError: 'network');
    expect(resolveRedirect(failed, '/'), '/splash');
  });

  test('2. signed out: private routes go to sign-in, public routes stay', () {
    expect(resolveRedirect(SessionSnapshot.signedOut(), '/team'), '/sign-in');
    expect(resolveRedirect(SessionSnapshot.signedOut(), '/splash'), '/sign-in');
    for (final p in ['/sign-in', '/sign-up', '/otp', '/check-email', '/forgot-password']) {
      expect(resolveRedirect(SessionSnapshot.signedOut(), p), isNull, reason: p);
    }
  });

  test('3. signed in on a public route or splash goes home', () {
    expect(resolveRedirect(signedIn(), '/sign-in'), '/');
    expect(resolveRedirect(signedIn(), '/splash'), '/');
  });

  test('4. owner console needs platform admin', () {
    expect(resolveRedirect(signedIn(), '/owner'), '/');
    expect(resolveRedirect(signedIn(), '/owner/firms/x'), '/');
    expect(resolveRedirect(signedIn(admin: true), '/owner'), isNull);
  });

  test('5. no firms: create one, except a platform admin in the owner console', () {
    final none = signedIn(firms: const [], active: null);
    expect(resolveRedirect(none, '/'), '/onboarding/create-firm');
    expect(resolveRedirect(none, '/onboarding/create-firm'), isNull);
    final adminNone = signedIn(firms: const [], active: null, admin: true);
    expect(resolveRedirect(adminNone, '/owner'), isNull);
    expect(resolveRedirect(adminNone, '/'), '/onboarding/create-firm');
  });

  test('6. Review Focus #5: a stale or missing active firm goes to select-firm', () {
    expect(resolveRedirect(signedIn(firms: const ['a', 'b'], active: 'z'), '/'), '/select-firm');
    expect(resolveRedirect(signedIn(firms: const ['a', 'b'], active: null), '/team'), '/select-firm');
    expect(resolveRedirect(signedIn(firms: const ['a', 'b'], active: null), '/select-firm'), isNull);
  });

  test('7. otherwise stay', () {
    expect(resolveRedirect(signedIn(), '/'), isNull);
    expect(resolveRedirect(signedIn(), '/team'), isNull);
  });
}
