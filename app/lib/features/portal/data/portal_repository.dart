import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../dpr/models/dpr.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../projects/data/projects_repository.dart' show projectFilesBucket;
import '../models/portal.dart';

/// One method per portal RPC, named as the RPC in lower camel case, plus photo URLs.
abstract interface class PortalRepository {
  Future<List<PortalProjectCard>> portalProjects();
  Future<PortalProject> portalProject(String projectId);
  Future<Dpr> portalDpr(String dprId);
  Future<void> clientDecideVariation(String variationId, bool approve, String? comment);
  Future<String> clientSignoff(String projectId, SignoffKind kind, bool accept, String? comment);
  Future<String> photoUrl(String path);
}

final portalRepositoryProvider = Provider<PortalRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabasePortalRepository(ref.watch(supabaseClientProvider));
});

class SupabasePortalRepository implements PortalRepository {
  SupabasePortalRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<List<PortalProjectCard>> portalProjects() => guarded(() async {
        final rows = await _client.rpc('portal_projects') as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) PortalProjectCard.fromJson(r)];
      });

  @override
  Future<PortalProject> portalProject(String projectId) async =>
      PortalProject.fromJson(await _rpc<Map<String, dynamic>>('portal_project', {'p_project': projectId}));

  @override
  Future<Dpr> portalDpr(String dprId) async => Dpr.fromJson(await _rpc<Map<String, dynamic>>('portal_dpr', {'p_dpr': dprId}));

  @override
  Future<void> clientDecideVariation(String variationId, bool approve, String? comment) =>
      _rpc('client_decide_variation', {'p_variation': variationId, 'p_approve': approve, 'p_comment': comment});

  @override
  Future<String> clientSignoff(String projectId, SignoffKind kind, bool accept, String? comment) =>
      _rpc('client_signoff', {'p_project': projectId, 'p_kind': kind.db, 'p_accept': accept, 'p_comment': comment});

  @override
  Future<String> photoUrl(String path) => guarded(() => _client.storage.from(projectFilesBucket).createSignedUrl(path, 3600));
}
