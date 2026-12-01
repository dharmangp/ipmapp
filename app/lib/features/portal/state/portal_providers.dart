import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dpr/models/dpr.dart';
import '../data/portal_repository.dart';
import '../models/portal.dart';

PortalRepository _repo(Ref ref) => ref.watch(portalRepositoryProvider);

final portalProjectsProvider = FutureProvider<List<PortalProjectCard>>((ref) => _repo(ref).portalProjects());

final portalProjectProvider = FutureProvider.family<PortalProject, String>((ref, id) => _repo(ref).portalProject(id));

final portalDprProvider = FutureProvider.family<Dpr, String>((ref, id) => _repo(ref).portalDpr(id));

final portalPhotoUrlProvider = FutureProvider.family<String, String>((ref, path) => _repo(ref).photoUrl(path));

/// Re-reads the portal after a client action.
void refreshPortal(WidgetRef ref) {
  ref.invalidate(portalProjectsProvider);
  ref.invalidate(portalProjectProvider);
}
