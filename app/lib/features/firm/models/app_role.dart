/// Firm roles. Values match the `public.app_role` enum in the database.
enum AppRole {
  admin('admin', isCore: true),
  projectManager('project_manager', isCore: true),
  designer('designer', isCore: true),
  purchaseManager('purchase_manager', isCore: true),
  siteEngineer('site_engineer', isCore: true),
  accountant('accountant', isCore: true),
  rider('rider', isCore: true),
  labour('labour', isCore: false),
  contractor('contractor', isCore: false),
  client('client', isCore: false);

  const AppRole(this.db, {required this.isCore});

  /// The database value.
  final String db;

  /// Core roles are paid seats; labour, contractors and clients are free.
  final bool isCore;

  static AppRole fromDb(String value) =>
      AppRole.values.firstWhere((r) => r.db == value, orElse: () => throw ArgumentError.value(value, 'role'));
}
