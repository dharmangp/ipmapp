import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../../firm/ui/role_labels.dart';
import '../data/team_repository.dart';
import '../state/team_providers.dart';

/// Permissions (rows) × roles (columns). Admin is shown locked on. Switch keys: `perm.<role>.<key>`.
class RolePermissionsPage extends ConsumerWidget {
  const RolePermissionsPage({super.key, required this.firmId});

  final String firmId;

  Future<void> _set(BuildContext context, WidgetRef ref, AppRole role, String key, bool value) async {
    final l10n = AppLocalizations.of(context);
    try {
      await ref.read(teamRepositoryProvider).setPermission(firmId, role, key, value);
      ref.invalidate(permissionOverridesProvider(firmId));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(appErrorMessage(l10n, appErrorFrom(e)))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final catalog = ref.watch(permissionCatalogProvider);
    final overrides = ref.watch(permissionOverridesProvider(firmId));

    if (catalog.hasError || overrides.hasError) {
      return Center(child: Text(appErrorMessage(l10n, appErrorFrom(catalog.error ?? overrides.error!))));
    }
    final perms = catalog.value;
    final over = overrides.value;
    if (perms == null || over == null) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.rolePermissionsTitle, style: Theme.of(context).textTheme.titleLarge),
        Text(l10n.rolePermissionsBody, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 16,
            columns: [
              const DataColumn(label: SizedBox.shrink()),
              for (final r in AppRole.values) DataColumn(label: Text(roleLabel(l10n, r))),
            ],
            rows: [
              for (final p in perms)
                DataRow(cells: [
                  DataCell(SizedBox(width: 220, child: Text(p.description))),
                  for (final r in AppRole.values)
                    DataCell(Switch(
                      key: Key('perm.${r.db}.${p.key}'),
                      value: permissionAllowed(p, r, over),
                      onChanged: r == AppRole.admin ? null : (v) => _set(context, ref, r, p.key, v),
                    )),
                ]),
            ],
          ),
        ),
      ],
    );
  }
}
