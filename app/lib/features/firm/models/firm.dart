import 'app_role.dart';

/// A firm the signed-in user belongs to, with their roles in it.
class FirmSummary {
  const FirmSummary({required this.id, required this.name, required this.roles});

  final String id;
  final String name;
  final List<AppRole> roles;

  bool get isAdmin => roles.contains(AppRole.admin);

  @override
  bool operator ==(Object other) =>
      other is FirmSummary && other.id == id && other.name == name && _sameRoles(other.roles);

  bool _sameRoles(List<AppRole> o) => o.length == roles.length && o.every(roles.contains);

  @override
  int get hashCode => Object.hash(id, name, Object.hashAllUnordered(roles));
}
