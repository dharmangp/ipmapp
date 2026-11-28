import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../firm/models/app_role.dart';
import '../../firm/state/session_controller.dart';
import '../data/team_repository.dart';

final membersProvider = FutureProvider.family<List<Member>, String>(
  (ref, firmId) => ref.watch(teamRepositoryProvider).members(firmId),
);

final pendingInvitationsProvider = FutureProvider.family<List<Invitation>, String>(
  (ref, firmId) => ref.watch(teamRepositoryProvider).pendingInvitations(firmId),
);

final permissionCatalogProvider = FutureProvider<List<PermissionInfo>>(
  (ref) => ref.watch(teamRepositoryProvider).permissionCatalog(),
);

final permissionOverridesProvider = FutureProvider.family<Map<(AppRole, String), bool>, String>(
  (ref, firmId) => ref.watch(teamRepositoryProvider).permissionOverrides(firmId),
);

/// Whether the signed-in user holds [key] in the active firm. The server re-checks every write.
final myPermissionProvider = FutureProvider.family<bool, String>((ref, key) async {
  final firm = ref.watch(sessionControllerProvider).activeFirm;
  if (firm == null) return false;
  if (firm.isAdmin) return true;
  final catalog = await ref.watch(permissionCatalogProvider.future);
  final overrides = await ref.watch(permissionOverridesProvider(firm.id).future);
  final info = catalog.where((p) => p.key == key).firstOrNull;
  if (info == null) return false;
  return firm.roles.any((r) => permissionAllowed(info, r, overrides));
});
