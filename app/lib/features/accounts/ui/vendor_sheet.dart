import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../team/state/team_providers.dart';
import '../data/accounts_repository.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'money_labels.dart';

/// Vendor master: contact, GSTIN, credit days, rating, bank details (accounts only), documents, ledger, settle.
class VendorSheet extends ConsumerStatefulWidget {
  const VendorSheet({super.key, required this.firmId, this.vendorId});

  final String firmId;
  final String? vendorId;

  @override
  ConsumerState<VendorSheet> createState() => _VendorSheetState();
}

class _VendorSheetState extends ConsumerState<VendorSheet> {
  final _c = {
    for (final k in ['name', 'phone', 'gstin', 'contact', 'email', 'address', 'credit', 'notes', 'bankName', 'account', 'ifsc', 'upi'])
      k: TextEditingController(),
  };
  int? _rating;
  bool _loaded = false;
  bool _saving = false;
  List<({String name, String path})> _files = const [];

  @override
  void initState() {
    super.initState();
    _c['credit']!.text = '0';
    if (widget.vendorId == null) {
      _loaded = true;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  Future<void> _load() async {
    final repo = ref.read(accountsRepositoryProvider);
    final v = await runMaterialsAction(context, () => repo.getVendor(widget.vendorId!));
    if (!mounted || v == null) return;
    final canBank = await ref.read(myPermissionProvider('accounts.manage').future) ||
        await ref.read(myPermissionProvider('money.view').future);
    if (!mounted) return;
    final bank = canBank ? await runMaterialsAction(context, () => repo.getVendorBank(widget.vendorId!)) : null;
    if (!mounted) return;
    final files = await runMaterialsAction(context, () => repo.vendorFiles(widget.vendorId!));
    if (!mounted) return;
    setState(() {
      _c['name']!.text = v.name;
      _c['phone']!.text = v.phone ?? '';
      _c['gstin']!.text = v.gstin ?? '';
      _c['contact']!.text = v.contactName ?? '';
      _c['email']!.text = v.email ?? '';
      _c['address']!.text = v.address ?? '';
      _c['credit']!.text = '${v.creditDays}';
      _c['notes']!.text = v.notes ?? '';
      _rating = v.rating;
      _c['bankName']!.text = bank?.bankName ?? '';
      _c['account']!.text = bank?.accountNo ?? '';
      _c['ifsc']!.text = bank?.ifsc ?? '';
      _c['upi']!.text = bank?.upiId ?? '';
      _files = files ?? const [];
      _loaded = true;
    });
  }

  String? _t(String k) => _c[k]!.text.trim().isEmpty ? null : _c[k]!.text.trim();

  Future<void> _save(bool canBank) async {
    setState(() => _saving = true);
    final repo = ref.read(accountsRepositoryProvider);
    final navigator = Navigator.of(context);
    final id = await runMaterialsAction(context, () async {
      final id = await repo.upsertVendor(widget.firmId, {
        if (widget.vendorId != null) 'id': widget.vendorId,
        'name': _t('name'), 'phone': _t('phone'), 'gstin': _t('gstin'), 'contact_name': _t('contact'), 'email': _t('email'),
        'address': _t('address'), 'credit_days': int.tryParse(_c['credit']!.text.trim()) ?? 0, 'rating': _rating,
        'notes': _t('notes'),
      });
      if (canBank && (_t('bankName') ?? _t('account') ?? _t('ifsc') ?? _t('upi')) != null) {
        await repo.setVendorBank(id, VendorBank(bankName: _t('bankName'), accountNo: _t('account'), ifsc: _t('ifsc'), upiId: _t('upi')));
      }
      return id;
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (id != null) {
      refreshMoney(ref);
      if (navigator.canPop()) navigator.pop(true);
    }
  }

  Widget _field(String key, String label, {TextInputType? type}) => TextField(
        key: Key('vendor.$key'),
        controller: _c[key],
        keyboardType: type,
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    bool can(String key) => ref.watch(myPermissionProvider(key)).value ?? false;
    final canBank = can('accounts.manage');
    final canEdit = canBank || can('catalog.manage') || can('materials.buy');
    if (!_loaded) return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    final name = _c['name']!.text.trim();

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.vendorTitle, style: Theme.of(context).textTheme.titleLarge),
          _field('name', l10n.vendorName),
          _field('contact', l10n.vendorContact),
          _field('phone', l10n.vendorPhone, type: TextInputType.phone),
          _field('email', l10n.vendorEmail, type: TextInputType.emailAddress),
          _field('gstin', l10n.vendorGstin),
          _field('address', l10n.vendorAddress),
          _field('credit', l10n.vendorCredit, type: TextInputType.number),
          const SizedBox(height: 8),
          Row(children: [
            Text(l10n.vendorRating),
            for (var i = 1; i <= 5; i++)
              IconButton(
                key: Key('vendor.star.$i'),
                icon: Icon((_rating ?? 0) >= i ? Icons.star : Icons.star_border),
                onPressed: canEdit ? () => setState(() => _rating = _rating == i ? null : i) : null,
              ),
          ]),
          _field('notes', l10n.vendorNotes),
          if (canBank) ...[
            const SizedBox(height: 12),
            Text(l10n.vendorBank, style: Theme.of(context).textTheme.titleMedium),
            _field('bankName', l10n.vendorBankName),
            _field('account', l10n.vendorAccount),
            _field('ifsc', l10n.vendorIfsc),
            _field('upi', l10n.vendorUpi),
          ],
          if (widget.vendorId != null) ...[
            const SizedBox(height: 12),
            for (final f in _files) ListTile(dense: true, leading: const Icon(Icons.description_outlined), title: Text(f.name)),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (canEdit)
                OutlinedButton.icon(
                  key: const Key('vendor.addFile'),
                  onPressed: () async {
                    final file = await ref.read(pickersProvider).document();
                    if (file == null || !context.mounted) return;
                    await runMaterialsAction(context,
                        () => ref.read(accountsRepositoryProvider).addVendorDocument(widget.firmId, widget.vendorId!, file.name, file.bytes, file.mime));
                    await _load();
                  },
                  icon: const Icon(Icons.attach_file),
                  label: Text(l10n.vendorAddFile),
                ),
              OutlinedButton(
                key: const Key('vendor.ledger'),
                onPressed: () => context.push('/ledger/vendor/${widget.vendorId}?name=${Uri.encodeQueryComponent(name)}'),
                child: Text(l10n.vendorLedger),
              ),
              if (canBank)
                OutlinedButton(
                  key: const Key('vendor.settle'),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final today = DateUtils.dateOnly(DateTime.now());
                    var upTo = today.subtract(const Duration(days: 1));
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => StatefulBuilder(
                        builder: (ctx, setState) => AlertDialog(
                          title: Text(l10n.settleTitle),
                          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l10n.settleBody),
                            TextButton.icon(
                              key: const Key('settle.date'),
                              icon: const Icon(Icons.event_outlined),
                              label: Text(l10n.vendorSettleUpTo(shortDate(ctx, upTo))),
                              onPressed: () async {
                                final d = await pickDate(ctx, upTo, last: today);
                                if (d != null) setState(() => upTo = d);
                              },
                            ),
                          ]),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
                            FilledButton(key: const Key('settle.confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.settleTitle)),
                          ],
                        ),
                      ),
                    );
                    if (ok != true || !context.mounted) return;
                    final id = await runMaterialsAction(context,
                        () => ref.read(accountsRepositoryProvider).settleVendor(widget.vendorId!, upTo, false, null),
                        after: () => refreshMoney(ref));
                    if (id != null) messenger.showSnackBar(SnackBar(content: Text(l10n.vendorSettled)));
                  },
                  child: Text(l10n.vendorSettle),
                ),
            ]),
          ],
          const SizedBox(height: 12),
          if (canEdit)
            FilledButton(
              key: const Key('vendor.save'),
              onPressed: !_saving && name.length >= 2 ? () => _save(canBank) : null,
              child: Text(l10n.actionSave),
            ),
        ]),
      ),
    );
  }
}
