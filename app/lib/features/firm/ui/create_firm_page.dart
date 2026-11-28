import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/validation/gstin.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/ui/auth_shell.dart';
import '../state/session_controller.dart';

/// For a signed-in person with no firm yet (e.g. signed in with Google or OTP first).
class CreateFirmPage extends ConsumerStatefulWidget {
  const CreateFirmPage({super.key});

  @override
  ConsumerState<CreateFirmPage> createState() => _CreateFirmPageState();
}

class _CreateFirmPageState extends ConsumerState<CreateFirmPage> {
  final _name = TextEditingController();
  final _gstin = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _gstin.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _gstin.dispose();
    super.dispose();
  }

  bool get _valid {
    final n = _name.text.trim().length;
    return n >= 2 && n <= 120 && (_gstin.text.trim().isEmpty || isValidGstin(_gstin.text));
  }

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(sessionControllerProvider.notifier).createFirm(
            _name.text.trim(),
            _gstin.text.trim().isEmpty ? null : normalizeGstin(_gstin.text),
          );
    } catch (e) {
      if (mounted) showAuthError(context, appErrorMessage(l10n, appErrorFrom(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final gstinBad = _gstin.text.trim().isNotEmpty && !isValidGstin(_gstin.text);
    return AuthShell(
      title: l10n.createFirmTitle,
      subtitle: l10n.createFirmBody,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('createFirm.name'),
            controller: _name,
            decoration: InputDecoration(labelText: l10n.fieldFirmName),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('createFirm.gstin'),
            controller: _gstin,
            decoration: InputDecoration(
              labelText: l10n.fieldGstinOptional,
              errorText: gstinBad ? l10n.errorInvalidGstin : null,
            ),
            textCapitalization: TextCapitalization.characters,
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('createFirm.submit'),
            onPressed: _busy || !_valid ? null : _create,
            child: Text(l10n.actionCreateFirm),
          ),
          TextButton(
            onPressed: () => ref.read(sessionControllerProvider.notifier).signOut(),
            child: Text(l10n.actionSignOut),
          ),
        ],
      ),
    );
  }
}
