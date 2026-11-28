import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/models/app_role.dart';

class Member {
  const Member({required this.userId, this.fullName, this.email, this.phone, required this.roles});

  final String userId;
  final String? fullName;
  final String? email;
  final String? phone;
  final List<AppRole> roles;

  String get displayName => fullName ?? email ?? phone ?? userId;

  bool get holdsCoreSeat => roles.any((r) => r.isCore);
}

class Invitation {
  const Invitation({required this.id, this.email, this.phone, required this.roles});

  final String id;
  final String? email;
  final String? phone;
  final List<AppRole> roles;

  String get contact => [email, phone].whereType<String>().join(' · ');
}

class PermissionInfo {
  const PermissionInfo({required this.key, required this.description, required this.defaultRoles});

  final String key;
  final String description;
  final List<AppRole> defaultRoles;
}

/// Effective permission: admin always; otherwise the override, or the catalog default.
bool permissionAllowed(PermissionInfo p, AppRole role, Map<(AppRole, String), bool> overrides) =>
    role == AppRole.admin || (overrides[(role, p.key)] ?? p.defaultRoles.contains(role));

abstract interface class TeamRepository {
  Future<List<Member>> members(String firmId);

  Future<List<Invitation>> pendingInvitations(String firmId);

  /// Phone must already be E.164 (`+91…`).
  Future<void> invite(String firmId, {String? email, String? phone, required List<AppRole> roles});

  Future<void> updateRoles(String firmId, String userId, List<AppRole> roles);

  Future<void> remove(String firmId, String userId);

  Future<void> cancelInvitation(String invitationId);

  Future<List<PermissionInfo>> permissionCatalog();

  /// Only the overrides stored for this firm; combine with [permissionAllowed].
  Future<Map<(AppRole, String), bool>> permissionOverrides(String firmId);

  Future<void> setPermission(String firmId, AppRole role, String key, bool allowed);
}

final teamRepositoryProvider =
    Provider<TeamRepository>((ref) => SupabaseTeamRepository(ref.watch(supabaseClientProvider)));

List<AppRole> _roles(Object? raw) => [for (final r in raw as List) AppRole.fromDb(r as String)];

class SupabaseTeamRepository implements TeamRepository {
  SupabaseTeamRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Member>> members(String firmId) => guarded(() async {
        final rows = await _client.rpc('list_firm_members', params: {'p_firm_id': firmId}) as List;
        return [
          for (final r in rows.cast<Map<String, dynamic>>())
            Member(
              userId: r['user_id'] as String,
              fullName: r['full_name'] as String?,
              email: r['email'] as String?,
              phone: r['phone'] as String?,
              roles: _roles(r['roles']),
            ),
        ];
      });

  @override
  Future<List<Invitation>> pendingInvitations(String firmId) => guarded(() async {
        final rows = await _client
            .from('invitations')
            .select('id, email, phone, roles')
            .eq('firm_id', firmId)
            .isFilter('accepted_at', null)
            .order('created_at');
        return [
          for (final r in rows)
            Invitation(
              id: r['id'] as String,
              email: r['email'] as String?,
              phone: r['phone'] as String?,
              roles: _roles(r['roles']),
            ),
        ];
      });

  @override
  Future<void> invite(String firmId, {String? email, String? phone, required List<AppRole> roles}) =>
      guarded(() => _client.rpc('invite_member', params: {
            'p_firm_id': firmId,
            'p_email': email,
            'p_phone': phone,
            'p_roles': [for (final r in roles) r.db],
          }));

  @override
  Future<void> updateRoles(String firmId, String userId, List<AppRole> roles) =>
      guarded(() => _client.rpc('update_member_roles', params: {
            'p_firm_id': firmId,
            'p_user_id': userId,
            'p_roles': [for (final r in roles) r.db],
          }));

  @override
  Future<void> remove(String firmId, String userId) =>
      guarded(() => _client.rpc('remove_member', params: {'p_firm_id': firmId, 'p_user_id': userId}));

  @override
  Future<void> cancelInvitation(String invitationId) =>
      guarded(() => _client.rpc('cancel_invitation', params: {'p_invitation_id': invitationId}));

  @override
  Future<List<PermissionInfo>> permissionCatalog() => guarded(() async {
        final rows = await _client.from('permission_catalog').select('key, description, default_roles').order('key');
        return [
          for (final r in rows)
            PermissionInfo(
              key: r['key'] as String,
              description: r['description'] as String,
              defaultRoles: _roles(r['default_roles']),
            ),
        ];
      });

  @override
  Future<Map<(AppRole, String), bool>> permissionOverrides(String firmId) => guarded(() async {
        final rows =
            await _client.from('role_permissions').select('role, permission_key, allowed').eq('firm_id', firmId);
        return {
          for (final r in rows)
            (AppRole.fromDb(r['role'] as String), r['permission_key'] as String): r['allowed'] as bool,
        };
      });

  @override
  Future<void> setPermission(String firmId, AppRole role, String key, bool allowed) =>
      guarded(() => _client.rpc('set_role_permission', params: {
            'p_firm_id': firmId,
            'p_role': role.db,
            'p_key': key,
            'p_allowed': allowed,
          }));
}
