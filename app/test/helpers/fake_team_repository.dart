import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/team/data/team_repository.dart';

class FakeTeamRepository implements TeamRepository {
  final calls = <String, List<Object?>>{};
  Object? throwOnNext;
  List<Member> membersList = const [];
  List<Invitation> invitationsList = const [];
  List<PermissionInfo> catalog = const [
    PermissionInfo(key: 'members.manage', description: 'Invite, edit and remove team members', defaultRoles: [AppRole.admin]),
    PermissionInfo(key: 'money.view', description: 'See payments, dues and balances', defaultRoles: [AppRole.admin, AppRole.accountant]),
  ];
  Map<(AppRole, String), bool> overrides = {};

  Future<void> _record(String name, List<Object?> args) async {
    calls.putIfAbsent(name, () => []).add(args);
    final e = throwOnNext;
    if (e != null) {
      throwOnNext = null;
      throw e;
    }
  }

  @override
  Future<List<Member>> members(String firmId) async => membersList;

  @override
  Future<List<Invitation>> pendingInvitations(String firmId) async => invitationsList;

  @override
  Future<void> invite(String firmId, {String? email, String? phone, required List<AppRole> roles}) =>
      _record('invite', [firmId, email, phone, roles]);

  @override
  Future<void> updateRoles(String firmId, String userId, List<AppRole> roles) =>
      _record('updateRoles', [firmId, userId, roles]);

  @override
  Future<void> remove(String firmId, String userId) => _record('remove', [firmId, userId]);

  @override
  Future<void> cancelInvitation(String invitationId) => _record('cancelInvitation', [invitationId]);

  @override
  Future<List<PermissionInfo>> permissionCatalog() async => catalog;

  @override
  Future<Map<(AppRole, String), bool>> permissionOverrides(String firmId) async => overrides;

  @override
  Future<void> setPermission(String firmId, AppRole role, String key, bool allowed) =>
      _record('setPermission', [firmId, role, key, allowed]);
}
