import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/validation/gstin.dart';
import '../../../core/validation/phone.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../../firm/state/session_controller.dart';
import '../../projects/ui/project_form.dart' show currentLocation;
import '../../team/state/team_providers.dart';
import '../data/materials_repository.dart';
import '../models/catalog.dart';
import '../state/materials_providers.dart';
import 'materials_helpers.dart';

/// Firm stores (admins edit) and the minimal vendor list (purchase or catalogue rights edit).
class StoresVendorsTab extends ConsumerWidget {
  const StoresVendorsTab({super.key});

  Future<void> _store(BuildContext context, WidgetRef ref, String firmId, [Store? store]) async {
    final saved = await showModalBottomSheet<bool>(
        context: context, isScrollControlled: true, builder: (_) => _StoreSheet(firmId: firmId, store: store));
    if (saved == true) ref.invalidate(storesProvider(firmId));
  }

  Future<void> _vendor(BuildContext context, WidgetRef ref, String firmId, [Vendor? vendor]) async {
    final saved = await showModalBottomSheet<bool>(
        context: context, isScrollControlled: true, builder: (_) => _VendorSheet(firmId: firmId, vendor: vendor));
    if (saved == true) ref.invalidate(vendorsProvider(firmId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firm = ref.watch(sessionControllerProvider).activeFirm;
    if (firm == null) return const SizedBox.shrink();
    final isAdmin = firm.roles.contains(AppRole.admin);
    final canVendors = (ref.watch(myPermissionProvider('materials.buy')).value ?? false) ||
        (ref.watch(myPermissionProvider('catalog.manage')).value ?? false);
    final stores = ref.watch(storesProvider(firm.id));
    final vendors = ref.watch(vendorsProvider(firm.id));
    final theme = Theme.of(context);

    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      Row(children: [
        Expanded(child: Text(l10n.storesTitle, style: theme.textTheme.titleMedium)),
        if (isAdmin)
          TextButton.icon(
            key: const Key('store.add'),
            onPressed: () => _store(context, ref, firm.id),
            icon: const Icon(Icons.add),
            label: Text(l10n.storeAdd),
          ),
      ]),
      asyncBody(context, stores, (rows) {
        if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(12), child: Text(l10n.storesEmpty));
        return Column(children: [
          for (final s in rows)
            Card(
              child: ListTile(
                leading: const Icon(Icons.warehouse_outlined),
                title: Text(s.name),
                subtitle: Text([
                  if (s.address != null) s.address!,
                  l10n.storeRadius(s.geofenceM),
                  if (!s.active) l10n.storeInactive,
                ].join(' · ')),
                onTap: isAdmin ? () => _store(context, ref, firm.id, s) : null,
              ),
            ),
        ]);
      }, onRetry: () => ref.invalidate(storesProvider(firm.id))),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: Text(l10n.vendorsTitle, style: theme.textTheme.titleMedium)),
        if (canVendors)
          TextButton.icon(
            key: const Key('vendor.add'),
            onPressed: () => _vendor(context, ref, firm.id),
            icon: const Icon(Icons.add),
            label: Text(l10n.vendorNew),
          ),
      ]),
      asyncBody(context, vendors, (rows) {
        if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(12), child: Text(l10n.vendorsEmpty));
        return Column(children: [
          for (final v in rows)
            Card(
              child: ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: Text(v.name),
                subtitle: Text([if (v.phone != null) v.phone!, if (v.gstin != null) v.gstin!].join(' · ')),
                onTap: canVendors ? () => _vendor(context, ref, firm.id, v) : null,
              ),
            ),
        ]);
      }, onRetry: () => ref.invalidate(vendorsProvider(firm.id))),
    ]);
  }
}

class _StoreSheet extends ConsumerStatefulWidget {
  const _StoreSheet({required this.firmId, this.store});

  final String firmId;
  final Store? store;

  @override
  ConsumerState<_StoreSheet> createState() => _StoreSheetState();
}

class _StoreSheetState extends ConsumerState<_StoreSheet> {
  late final _name = TextEditingController(text: widget.store?.name ?? '');
  late final _address = TextEditingController(text: widget.store?.address ?? '');
  late final _radius = TextEditingController(text: '${widget.store?.geofenceM ?? 70}');
  late double? _lat = widget.store?.lat;
  late double? _lng = widget.store?.lng;
  late bool _active = widget.store?.active ?? true;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _radius.dispose();
    super.dispose();
  }

  int? get _radiusValue {
    final v = int.tryParse(_radius.text.trim());
    return v != null && v >= 20 && v <= 1000 ? v : null;
  }

  bool get _valid => _name.text.trim().length >= 2 && _radiusValue != null;

  Future<void> _save() async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final id = await runMaterialsAction(
        context,
        () => ref.read(materialsRepositoryProvider).upsertStore(widget.firmId, {
              if (widget.store != null) 'id': widget.store!.id,
              'name': _name.text.trim(),
              'address': _address.text.trim(),
              'lat': _lat,
              'lng': _lng,
              'geofence_m': _radiusValue,
              'active': _active,
            }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.store == null ? l10n.storeAdd : l10n.storeEdit, style: Theme.of(context).textTheme.titleLarge),
        TextField(
          key: const Key('store.name'),
          controller: _name,
          decoration: InputDecoration(labelText: l10n.storeName),
          onChanged: (_) => setState(() {}),
        ),
        TextField(controller: _address, decoration: InputDecoration(labelText: l10n.storeAddress)),
        const SizedBox(height: 8),
        Row(children: [
          OutlinedButton.icon(
            onPressed: () async {
              final loc = await currentLocation();
              if (loc != null && mounted) {
                setState(() {
                  _lat = loc.$1;
                  _lng = loc.$2;
                });
              }
            },
            icon: const Icon(Icons.my_location),
            label: Text(l10n.storeUseLocation),
          ),
          const SizedBox(width: 8),
          if (_lat != null) Text('${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}'),
        ]),
        TextField(
          controller: _radius,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l10n.storeRadiusLabel, suffixText: 'm'),
          onChanged: (_) => setState(() {}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.storeActive),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.actionCancel)),
          const SizedBox(width: 8),
          FilledButton(key: const Key('store.save'), onPressed: _valid && !_busy ? _save : null, child: Text(l10n.actionSave)),
        ]),
      ]),
    );
  }
}

class _VendorSheet extends ConsumerStatefulWidget {
  const _VendorSheet({required this.firmId, this.vendor});

  final String firmId;
  final Vendor? vendor;

  @override
  ConsumerState<_VendorSheet> createState() => _VendorSheetState();
}

class _VendorSheetState extends ConsumerState<_VendorSheet> {
  late final _name = TextEditingController(text: widget.vendor?.name ?? '');
  late final _phone = TextEditingController(text: widget.vendor?.phone ?? '');
  late final _gstin = TextEditingController(text: widget.vendor?.gstin ?? '');
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _gstin.dispose();
    super.dispose();
  }

  bool get _gstinOk => _gstin.text.trim().isEmpty || isValidGstin(_gstin.text);
  bool get _phoneOk => _phone.text.trim().isEmpty || normalizeIndianPhone(_phone.text) != null;
  bool get _valid => _name.text.trim().length >= 2 && _gstinOk && _phoneOk;

  Future<void> _save() async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final id = await runMaterialsAction(
        context,
        () => ref.read(materialsRepositoryProvider).upsertVendor(widget.firmId, {
              if (widget.vendor != null) 'id': widget.vendor!.id,
              'name': _name.text.trim(),
              'phone': _phone.text.trim().isEmpty ? null : normalizeIndianPhone(_phone.text),
              'gstin': _gstin.text.trim().isEmpty ? null : normalizeGstin(_gstin.text),
            }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.vendor == null ? l10n.vendorNew : l10n.vendorEdit, style: Theme.of(context).textTheme.titleLarge),
        TextField(
          key: const Key('vendor.name'),
          controller: _name,
          decoration: InputDecoration(labelText: l10n.vendorName),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          key: const Key('vendor.phone'),
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: l10n.vendorPhone, errorText: _phoneOk ? null : l10n.errorInvalidPhone),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          key: const Key('vendor.gstin'),
          controller: _gstin,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: l10n.vendorGstin, errorText: _gstinOk ? null : l10n.errorInvalidGstin),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.actionCancel)),
          const SizedBox(width: 8),
          FilledButton(key: const Key('vendor.save'), onPressed: _valid && !_busy ? _save : null, child: Text(l10n.actionSave)),
        ]),
      ]),
    );
  }
}
