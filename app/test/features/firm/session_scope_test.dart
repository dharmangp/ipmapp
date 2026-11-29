import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/supabase/supabase_providers.dart';
import 'package:ipmapp/features/auth/data/auth_repository.dart';
import 'package:ipmapp/features/ffe/data/ffe_repository.dart';
import 'package:ipmapp/features/firm/data/firm_repository.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/firm/models/firm.dart';
import 'package:ipmapp/features/firm/state/active_firm_store.dart';
import 'package:ipmapp/features/firm/state/session_controller.dart';
import 'package:ipmapp/features/materials/data/materials_repository.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_firm_repository.dart';

void main() {
  test('signing out and in as someone else drops every cached repository', () async {
    final auth = FakeAuthRepository(signedIn: true);
    final container = ProviderContainer(overrides: [
      supabaseClientProvider.overrideWithValue(SupabaseClient('http://localhost:54321', 'test-key')),
      authRepositoryProvider.overrideWithValue(auth),
      firmRepositoryProvider.overrideWithValue(
          FakeFirmRepository(firms: const [FirmSummary(id: 'f1', name: 'Mehta Interiors', roles: [AppRole.admin])])),
      activeFirmStoreProvider.overrideWithValue(FakeActiveFirmStore(null)),
    ]);
    addTearDown(container.dispose);
    container.read(sessionControllerProvider);
    await container.read(sessionControllerProvider.notifier).ready;

    final watched = [materialsRepositoryProvider, ffeRepositoryProvider, projectsRepositoryProvider];
    final before = [for (final p in watched) container.read(p)];

    // Nothing reads the repositories while signed out, as on the sign-in screen.
    auth.emitSignedIn(false);
    await Future<void>.delayed(Duration.zero);
    auth.emitSignedIn(true);
    await Future<void>.delayed(Duration.zero);
    await container.read(sessionControllerProvider.notifier).ready;

    final after = [for (final p in watched) container.read(p)];
    for (var i = 0; i < watched.length; i++) {
      expect(identical(before[i], after[i]), isFalse, reason: 'repository $i still belongs to the previous session');
    }
  });
}
