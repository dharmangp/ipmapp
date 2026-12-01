import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../data/accounts_repository.dart';
import '../logic/invoice_pdf.dart' show stateLabel;
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'bill_sheet.dart' show rupeesText;

/// The firm's billing profile: what invoices print (legal name, address, GSTIN, state, bank, terms, logo),
/// and the single-expense cap.
class FirmProfilePage extends ConsumerStatefulWidget {
  const FirmProfilePage({super.key});

  @override
  ConsumerState<FirmProfilePage> createState() => _FirmProfilePageState();
}

class _FirmProfilePageState extends ConsumerState<FirmProfilePage> {
  final _c = {
    for (final k in ['legal', 'address', 'phone', 'email', 'gstin', 'bankName', 'account', 'ifsc', 'upi', 'terms', 'cap'])
      k: TextEditingController(),
  };
  String? _state;
  String? _logoPath;
  bool _loaded = false;
  bool _saving = false;

  void _fill(FirmProfile p) {
    _loaded = true;
    _c['legal']!.text = p.legalName ?? '';
    _c['address']!.text = p.address ?? '';
    _c['phone']!.text = p.phone ?? '';
    _c['email']!.text = p.email ?? '';
    _c['gstin']!.text = p.gstin ?? '';
    _c['bankName']!.text = p.bankName ?? '';
    _c['account']!.text = p.bankAccount ?? '';
    _c['ifsc']!.text = p.bankIfsc ?? '';
    _c['upi']!.text = p.upiId ?? '';
    _c['terms']!.text = p.invoiceTerms ?? '';
    _c['cap']!.text = p.expenseCapPaise == null ? '' : rupeesText(p.expenseCapPaise!);
    _state = p.stateCode;
    _logoPath = p.logoPath;
  }

  String _t(String k) => _c[k]!.text.trim();

  Future<void> _save(String firmId) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    var done = false;
    await runMaterialsAction(context, () async {
      await ref.read(accountsRepositoryProvider).updateFirmProfile(firmId, {
        'legal_name': _t('legal'), 'address': _t('address'), 'phone': _t('phone'), 'email': _t('email'),
        'gstin': _t('gstin').toUpperCase(), 'state_code': _state ?? '', 'bank_name': _t('bankName'), 'bank_account': _t('account'),
        'bank_ifsc': _t('ifsc').toUpperCase(), 'upi_id': _t('upi'), 'invoice_terms': _t('terms'), 'logo_path': _logoPath ?? '',
        'expense_cap_paise': _t('cap').isEmpty ? null : rupeesToPaise(_t('cap')),
      });
      done = true;
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (done) {
      refreshMoney(ref);
      messenger.showSnackBar(SnackBar(content: Text(l10n.firmSaved)));
    }
  }

  Future<void> _logo(String firmId) async {
    final picked = await ref.read(pickersProvider).photos(max: 1, maxWidth: 512);
    if (picked.isEmpty || !mounted) return;
    final path = await runMaterialsAction(context, () => ref.read(accountsRepositoryProvider).uploadLogo(firmId, picked.first.bytes));
    if (path != null && mounted) setState(() => _logoPath = path);
  }

  Widget _field(String key, String label, {TextInputType? type, int lines = 1}) => TextField(
        key: Key('firm.$key'),
        controller: _c[key],
        keyboardType: type,
        maxLines: lines,
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final profile = ref.watch(firmProfileProvider(firmId));
    if (!_loaded && profile.hasValue) _fill(profile.value!);
    if (!_loaded) return asyncBody(context, profile, (_) => const SizedBox.shrink());

    return Scaffold(
      appBar: AppBar(title: Text(l10n.firmSettings)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          if (_logoPath != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Image.network(ref.read(accountsRepositoryProvider).logoUrl(_logoPath!), height: 56,
                  errorBuilder: (_, _, _) => const SizedBox.shrink()),
            ),
          OutlinedButton.icon(
            key: const Key('firm.logo'),
            onPressed: () => _logo(firmId),
            icon: const Icon(Icons.image_outlined),
            label: Text(l10n.firmLogo),
          ),
        ]),
        _field('legal', l10n.firmLegalName),
        _field('address', l10n.firmAddress, lines: 2),
        _field('phone', l10n.firmPhone, type: TextInputType.phone),
        _field('email', l10n.firmEmail, type: TextInputType.emailAddress),
        _field('gstin', l10n.firmGstin),
        DropdownButtonFormField<String>(
          key: const Key('firm.state'),
          isExpanded: true,
          initialValue: _state,
          decoration: InputDecoration(labelText: l10n.firmState),
          items: [for (final c in indianStates.keys) DropdownMenuItem(value: c, child: Text(stateLabel(c)))],
          onChanged: (v) => setState(() => _state = v),
        ),
        _field('bankName', l10n.firmBankName),
        _field('account', l10n.firmBankAccount),
        _field('ifsc', l10n.firmBankIfsc),
        _field('upi', l10n.firmUpi),
        _field('terms', l10n.firmTerms, lines: 3),
        _field('cap', l10n.firmExpenseCap, type: const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 16),
        FilledButton(key: const Key('firm.save'), onPressed: _saving ? null : () => _save(firmId), child: Text(l10n.actionSave)),
      ]),
    );
  }
}
