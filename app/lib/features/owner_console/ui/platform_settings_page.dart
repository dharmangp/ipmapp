import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/validation/gstin.dart';
import '../../../l10n/app_localizations.dart';
import '../data/owner_console_repository.dart';
import '../state/owner_providers.dart';

/// Seller details printed on subscription GST invoices.
class PlatformSettingsPage extends ConsumerStatefulWidget {
  const PlatformSettingsPage({super.key});

  @override
  ConsumerState<PlatformSettingsPage> createState() => _PlatformSettingsPageState();
}

class _PlatformSettingsPageState extends ConsumerState<PlatformSettingsPage> {
  final _legalName = TextEditingController();
  final _gstin = TextEditingController();
  final _stateCode = TextEditingController();
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_legalName, _gstin, _stateCode]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _legalName.dispose();
    _gstin.dispose();
    _stateCode.dispose();
    super.dispose();
  }

  bool get _gstinOk => _gstin.text.trim().isEmpty || isValidGstin(_gstin.text);
  bool get _stateOk => _stateCode.text.trim().isEmpty || RegExp(r'^\d{2}$').hasMatch(_stateCode.text.trim());

  String? _blankToNull(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final repo = ref.read(ownerConsoleRepositoryProvider);
      final gstin = _gstin.text.trim().isEmpty ? null : normalizeGstin(_gstin.text);
      await repo.setSetting(PlatformSettingKeys.legalName, _blankToNull(_legalName.text));
      await repo.setSetting(PlatformSettingKeys.gstin, gstin);
      await repo.setSetting(PlatformSettingKeys.stateCode, _blankToNull(_stateCode.text) ?? gstin?.substring(0, 2));
      ref.invalidate(platformSettingsProvider);
      messenger.showSnackBar(SnackBar(content: Text(l10n.ownerSaved)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(appErrorMessage(l10n, appErrorFrom(e)))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(platformSettingsProvider);
    if (!_loaded && settings.hasValue) {
      final s = settings.value!;
      _legalName.text = (s[PlatformSettingKeys.legalName] as String?) ?? '';
      _gstin.text = (s[PlatformSettingKeys.gstin] as String?) ?? '';
      _stateCode.text = (s[PlatformSettingKeys.stateCode] as String?) ?? '';
      _loaded = true;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.platformSettingsTitle, style: Theme.of(context).textTheme.headlineSmall),
        Text(l10n.platformSettingsBody, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        TextField(
          key: const Key('settings.legalName'),
          controller: _legalName,
          decoration: InputDecoration(labelText: l10n.settingsLegalName),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('settings.gstin'),
          controller: _gstin,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: l10n.settingsGstin, errorText: _gstinOk ? null : l10n.errorInvalidGstin),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('settings.stateCode'),
          controller: _stateCode,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l10n.settingsStateCode, errorText: _stateOk ? null : l10n.errorInvalidInput),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('settings.save'),
          onPressed: _busy || !_gstinOk || !_stateOk ? null : _save,
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}
