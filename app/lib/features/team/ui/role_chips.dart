import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../../firm/ui/role_labels.dart';

/// Role picker grouped into paid seats and free roles. Chip keys: `<keyPrefix>.role.<db value>`.
class RoleChips extends StatelessWidget {
  const RoleChips({
    super.key,
    required this.keyPrefix,
    required this.selected,
    required this.onChanged,
    this.canGrantAdmin = true,
  });

  final String keyPrefix;

  /// Only admins may give or take the Admin role; others don't see the chip.
  final bool canGrantAdmin;
  final Set<AppRole> selected;
  final ValueChanged<Set<AppRole>> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget group(String title, Iterable<AppRole> roles) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text(title, style: Theme.of(context).textTheme.labelLarge),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final r in roles)
                  FilterChip(
                    key: Key('$keyPrefix.role.${r.db}'),
                    label: Text(roleLabel(l10n, r)),
                    selected: selected.contains(r),
                    onSelected: (on) => onChanged(on ? ({...selected, r}) : ({...selected}..remove(r))),
                  ),
              ],
            ),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        group(l10n.rolesPaidSeats, AppRole.values.where((r) => r.isCore && (canGrantAdmin || r != AppRole.admin))),
        group(l10n.rolesFree, AppRole.values.where((r) => !r.isCore)),
      ],
    );
  }
}
