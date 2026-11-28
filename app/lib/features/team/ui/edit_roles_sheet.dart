import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../data/team_repository.dart';
import 'role_chips.dart';

/// Change a member's roles or remove them. Pops `true` after a change was saved.
class EditRolesSheet extends ConsumerStatefulWidget {
  const EditRolesSheet({super.key, required this.firmId, required this.member, this.canGrantAdmin = true});

  final String firmId;
  final Member member;

  /// False for non-admin managers: the Admin role is hidden (the server refuses it too).
  final bool canGrantAdmin;

  @override
  ConsumerState<EditRolesSheet> createState() => _EditRolesSheetState();
}

class _EditRolesSheetState extends ConsumerState<EditRolesSheet> {
  late Set<AppRole> _roles = widget.member.roles.toSet();
  String? _error;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).maybePop(true);
    } catch (e) {
      if (mounted) setState(() => _error = appErrorMessage(l10n, appErrorFrom(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRemove() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.confirmRemoveTitle(widget.member.displayName)),
        content: Text(l10n.confirmRemoveBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l10n.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l10n.actionRemove)),
        ],
      ),
    );
    if (ok == true) {
      await _run(() => ref.read(teamRepositoryProvider).remove(widget.firmId, widget.member.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.member.displayName, style: Theme.of(context).textTheme.titleLarge),
          RoleChips(
            keyPrefix: 'editRoles',
            selected: _roles,
            canGrantAdmin: widget.canGrantAdmin,
            onChanged: (r) => setState(() => _roles = r),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('editRoles.save'),
            onPressed: _busy || _roles.isEmpty
                ? null
                : () => _run(() => ref.read(teamRepositoryProvider).updateRoles(
                      widget.firmId,
                      widget.member.userId,
                      AppRole.values.where(_roles.contains).toList(),
                    )),
            child: Text(l10n.actionSave),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('editRoles.remove'),
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: _busy ? null : _confirmRemove,
            child: Text(l10n.actionRemove),
          ),
        ],
      ),
    );
  }
}
