import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_repository.dart';
import '../data/firm_repository.dart';
import 'active_firm_store.dart';
import 'session_snapshot.dart';

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionSnapshot>(SessionController.new);

/// Counts sign-ins and sign-outs. Data repositories watch it, so results cached for one user are dropped
/// before the next person signs in on the same device, even if nothing was listening in between.
final signedInScopeProvider = NotifierProvider<SessionEpoch, int>(SessionEpoch.new);

class SessionEpoch extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// Owns the signed-in user's firm list and active firm. Routing reads it.
class SessionController extends Notifier<SessionSnapshot> {
  Completer<void> _ready = Completer<void>();

  /// Completes when the current load (if any) has finished. Used by tests and the splash screen.
  Future<void> get ready => _ready.future;

  @override
  SessionSnapshot build() {
    final auth = ref.watch(authRepositoryProvider);
    final sub = auth.signedInChanges().listen((signedIn) {
      ref.read(signedInScopeProvider.notifier).bump();
      if (signedIn) {
        unawaited(reload());
      } else {
        state = SessionSnapshot.signedOut();
      }
    });
    ref.onDispose(sub.cancel);

    if (!auth.isSignedIn) {
      _ready.complete();
      return SessionSnapshot.signedOut();
    }
    Future.microtask(reload);
    return SessionSnapshot.loading();
  }

  /// Re-reads invitations, firms and admin status. Safe to call any time.
  Future<void> reload() async {
    if (_ready.isCompleted) _ready = Completer<void>();
    state = SessionSnapshot.loading();
    final repo = ref.read(firmRepositoryProvider);
    final store = ref.read(activeFirmStoreProvider);
    try {
      // Create the sign-up firm first, so an owner who was also invited elsewhere still gets their own.
      await repo.bootstrapFromSignup();
      await repo.acceptPendingInvitations();
      final firms = await repo.myFirms();
      final isAdmin = await repo.isPlatformAdmin();

      var active = await store.read();
      final ids = [for (final f in firms) f.id];
      if (active != null && !ids.contains(active)) {
        active = null; // no longer a member: forget it
      }
      if (active == null && firms.length == 1) active = firms.single.id;
      await store.write(active);

      state = SessionSnapshot(
        loading: false,
        signedIn: true,
        isPlatformAdmin: isAdmin,
        firms: firms,
        activeFirmId: active,
      );
    } catch (e) {
      state = SessionSnapshot(
        loading: false,
        signedIn: true,
        isPlatformAdmin: false,
        firms: const [],
        activeFirmId: null,
        loadError: e.toString(),
      );
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  Future<void> selectFirm(String id) async {
    await ref.read(activeFirmStoreProvider).write(id);
    state = state.copyWith(activeFirmId: id);
  }

  /// Creates a firm, reloads, and makes the new firm active.
  Future<void> createFirm(String name, String? gstin) async {
    final id = await ref.read(firmRepositoryProvider).createFirm(name, gstin);
    await ref.read(activeFirmStoreProvider).write(id);
    await reload();
  }

  Future<void> signOut() => ref.read(authRepositoryProvider).signOut();
}
