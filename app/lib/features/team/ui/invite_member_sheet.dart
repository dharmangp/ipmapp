import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/validation/email.dart';
import '../../../core/validation/phone.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../data/team_repository.dart';
import 'role_chips.dart';

/// Invite by email, mobile, or both. Pops `true` when the invitation was saved.
class InviteMemberSheet extends ConsumerStatefulWidget {
  const InviteMemberSheet({super.key, required this.firmId, this.canGrantAdmin = true});

  final String firmId;

  /// False for non-admins who were given "manage members": they cannot invite admins.
  final bool canGrantAdmin;

  @override
  ConsumerState<InviteMemberSheet> createState() => _InviteMemberSheetState();
}

class _InviteMemberSheetState extends ConsumerState<InviteMemberSheet> {
  final _email = TextEditingController();
  final _phone = TextEditingController();
  Set<AppRole> _roles = {};
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _email.addListener(() => setState(() {}));
    _phone.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool get _emailOk => _email.text.trim().isEmpty || isValidEmail(_email.text);
  bool get _phoneOk => _phone.text.trim().isEmpty || normalizeIndianPhone(_phone.text) != null;
  bool get _hasContact => _email.text.trim().isNotEmpty || _phone.text.trim().isNotEmpty;
  bool get _valid => _hasContact && _emailOk && _phoneOk && _roles.isNotEmpty;

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(teamRepositoryProvider).invite(
            widget.firmId,
            email: _email.text.trim().isEmpty ? null : _email.text.trim().toLowerCase(),
            phone: _phone.text.trim().isEmpty ? null : normalizeIndianPhone(_phone.text),
            roles: AppRole.values.where(_roles.contains).toList(),
          );
      if (mounted) Navigator.of(context).maybePop(true);
    } catch (e) {
      if (mounted) setState(() => _error = appErrorMessage(l10n, appErrorFrom(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.inviteTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(l10n.inviteContactHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(
            key: const Key('invite.email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: l10n.fieldEmail, errorText: _emailOk ? null : l10n.errorInvalidEmail),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('invite.phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: l10n.fieldMobile,
              prefixText: '+91 ',
              errorText: _phoneOk ? null : l10n.errorInvalidPhone,
            ),
          ),
          RoleChips(
            keyPrefix: 'invite',
            selected: _roles,
            canGrantAdmin: widget.canGrantAdmin,
            onChanged: (r) => setState(() => _roles = r),
          ),
          if (_roles.any((r) => r.isCore))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(l10n.inviteSeatHint, style: Theme.of(context).textTheme.bodySmall),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('invite.submit'),
            onPressed: _busy || !_valid ? null : _submit,
            child: Text(l10n.actionInvite),
          ),
        ],
      ),
    );
  }
}
