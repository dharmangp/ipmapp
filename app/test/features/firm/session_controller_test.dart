import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/features/auth/data/auth_repository.dart';
import 'package:ipmapp/features/firm/data/firm_repository.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/firm/models/firm.dart';
import 'package:ipmapp/features/firm/state/active_firm_store.dart';
import 'package:ipmapp/features/firm/state/session_controller.dart';
import 'package:ipmapp/features/firm/state/session_snapshot.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_firm_repository.dart';

FirmSummary firm(String id) => FirmSummary(id: id, name: 'Firm $id', roles: const [AppRole.admin]);

void main() {
  Future<(ProviderContainer, FakeFirmRepository, FakeActiveFirmStore)> start({
    required bool signedIn,
    List<FirmSummary> firms = const [],
    String? stored,
  }) async {
    final repo = FakeFirmRepository(firms: firms);
    final store = FakeActiveFirmStore(stored);
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(FakeAuthRepository(signedIn: signedIn)),
      firmRepositoryProvider.overrideWithValue(repo),
      activeFirmStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(container.dispose);
    container.read(sessionControllerProvider);
    await container.read(sessionControllerProvider.notifier).ready;
    return (container, repo, store);
  }

  SessionSnapshot snap(ProviderContainer c) => c.read(sessionControllerProvider);

  test('signed out: not loading, no firms', () async {
    final (c, _, _) = await start(signedIn: false);
    expect(snap(c).signedIn, isFalse);
    expect(snap(c).loading, isFalse);
  });

  test('bootstraps the sign-up firm, then accepts invitations, before listing firms', () async {
    final (_, repo, _) = await start(signedIn: true, firms: [firm('a')]);
    expect(repo.log.take(3), ['bootstrap', 'accept', 'myFirms']);
  });

  test('a single firm is selected and remembered', () async {
    final (c, _, store) = await start(signedIn: true, firms: [firm('a')]);
    expect(snap(c).activeFirmId, 'a');
    expect(store.value, 'a');
  });

  test('a remembered firm is restored when still a member', () async {
    final (c, _, _) = await start(signedIn: true, firms: [firm('a'), firm('b')], stored: 'b');
    expect(snap(c).activeFirmId, 'b');
  });

  test('Review Focus #5: a remembered firm the user left is forgotten', () async {
    final (c, _, store) = await start(signedIn: true, firms: [firm('a'), firm('b')], stored: 'z');
    expect(snap(c).activeFirmId, isNull);
    expect(store.value, isNull);
  });

  test('a failed load is reported, not treated as "no firms"', () async {
    final repo = FakeFirmRepository()..failMyFirms = Exception('offline');
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(FakeAuthRepository(signedIn: true)),
      firmRepositoryProvider.overrideWithValue(repo),
      activeFirmStoreProvider.overrideWithValue(FakeActiveFirmStore()),
    ]);
    addTearDown(container.dispose);
    container.read(sessionControllerProvider);
    await container.read(sessionControllerProvider.notifier).ready;
    expect(snap(container).loadError, isNotNull);
    expect(snap(container).loading, isFalse);
  });

  test('selectFirm switches and remembers', () async {
    final (c, _, store) = await start(signedIn: true, firms: [firm('a'), firm('b')], stored: 'a');
    await c.read(sessionControllerProvider.notifier).selectFirm('b');
    expect(snap(c).activeFirmId, 'b');
    expect(store.value, 'b');
  });
}
