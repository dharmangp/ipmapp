import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../core/money/quantity.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/models/catalog.dart';
import '../../materials/state/materials_providers.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/models/project.dart';
import '../data/ffe_repository.dart';
import '../models/ffe_item.dart';
import 'ffe_labels.dart';

/// Add or edit one FF&E line. Pops true when saved.
class FfeItemSheet extends ConsumerStatefulWidget {
  const FfeItemSheet({super.key, required this.project, this.item, this.rooms = const []});

  final ProjectDetail project;
  final FfeItem? item;

  /// Rooms already in the schedule, offered as quick picks.
  final List<String> rooms;

  @override
  ConsumerState<FfeItemSheet> createState() => _FfeItemSheetState();
}

class _FfeItemSheetState extends ConsumerState<FfeItemSheet> {
  static const _textKeys = ['room', 'name', 'size', 'material', 'finish', 'colour_code', 'brand', 'model', 'unit', 'notes'];

  late final Map<String, TextEditingController> _c = {
    for (final k in _textKeys)
      k: TextEditingController(text: widget.item?.toJson()[k] as String? ?? (k == 'unit' ? 'nos' : '')),
  };
  late final _qty = TextEditingController(text: widget.item == null ? '1' : formatQty(widget.item!.qty, '').trim().replaceAll(',', ''));
  late final _budget = TextEditingController(text: _rupees(widget.item?.budgetRatePaise));
  late final _actual = TextEditingController(text: _rupees(widget.item?.actualRatePaise));
  late FfeCategory _category = widget.item?.category ?? FfeCategory.furniture;
  late FfeSupplyMode _supply = widget.item?.supplyMode ?? FfeSupplyMode.bought;
  late String? _vendor = widget.item?.vendorId;
  late String? _image = widget.item?.imagePath;
  late final Set<String> _activities = {...?widget.item?.activityIds};
  bool _busy = false;

  static String _rupees(int? p) => p == null ? '' : (p % 100 == 0 ? '${p ~/ 100}' : (p / 100).toStringAsFixed(2));

  @override
  void dispose() {
    for (final c in [..._c.values, _qty, _budget, _actual]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _rateOk(TextEditingController c) => c.text.trim().isEmpty || rupeesToPaise(c.text) != null;

  bool get _valid =>
      _c['room']!.text.trim().isNotEmpty &&
      _c['name']!.text.trim().isNotEmpty &&
      parseQty(_qty.text) != null &&
      _rateOk(_budget) &&
      _rateOk(_actual);

  Future<void> _pickImage() async {
    final picked = await ref.read(pickersProvider).photos(max: 1);
    if (picked.isEmpty || !mounted) return;
    final p = picked.first;
    setState(() => _busy = true);
    final path = await runMaterialsAction(context,
        () => ref.read(ffeRepositoryProvider).uploadFfeImage(widget.project.firmId, widget.project.id, p.bytes, p.name, p.mime));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (path != null) _image = path;
    });
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final item = <String, dynamic>{
      if (widget.item != null) 'id': widget.item!.id,
      for (final e in _c.entries) e.key: e.value.text.trim(),
      'qty': parseQty(_qty.text),
      'category': _category.db,
      'supply_mode': _supply.db,
      'vendor_id': _vendor,
      'image_path': _image,
      'budget_rate_paise': _budget.text.trim().isEmpty ? null : rupeesToPaise(_budget.text),
      'actual_rate_paise': _actual.text.trim().isEmpty ? null : rupeesToPaise(_actual.text),
      'activity_ids': _activities.toList(),
    };
    final id = await runMaterialsAction(context, () => ref.read(ffeRepositoryProvider).upsertFfeItem(widget.project.id, item));
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vendors = ref.watch(vendorsProvider(widget.project.firmId)).value ?? const <Vendor>[];
    final activities = [for (final p in widget.project.phases) ...p.activities.where((a) => a.parentId == null)];
    Widget field(String k, String label, {TextInputType? type}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            key: Key('ffe.field.$k'),
            controller: _c[k],
            keyboardType: type,
            decoration: InputDecoration(labelText: label),
            onChanged: (_) => setState(() {}),
          ),
        );
    Widget row(List<Widget> children) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: children[i])],
        ]);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.item == null ? l10n.ffeAdd : l10n.ffeEdit, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          field('room', '${l10n.ffeColRoom} *'),
          if (widget.rooms.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final r in widget.rooms) ActionChip(label: Text(r), onPressed: () => setState(() => _c['room']!.text = r)),
            ]),
          const SizedBox(height: 8),
          field('name', '${l10n.ffeColItem} *'),
          row([
            DropdownButtonFormField<FfeCategory>(
              isExpanded: true,
              initialValue: _category,
              decoration: InputDecoration(labelText: l10n.ffeColCategory),
              items: [for (final c in FfeCategory.values) DropdownMenuItem(value: c, child: Text(ffeCategoryLabel(l10n, c)))],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            DropdownButtonFormField<FfeSupplyMode>(
              isExpanded: true,
              initialValue: _supply,
              decoration: InputDecoration(labelText: l10n.ffeColSupply),
              items: [for (final m in FfeSupplyMode.values) DropdownMenuItem(value: m, child: Text(ffeSupplyLabel(l10n, m)))],
              onChanged: (v) => setState(() => _supply = v ?? _supply),
            ),
          ]),
          const SizedBox(height: 8),
          row([field('size', l10n.ffeColSize), field('material', l10n.ffeColMaterial)]),
          row([field('finish', l10n.ffeColFinish), field('colour_code', l10n.ffeColColour)]),
          row([field('brand', l10n.ffeColBrand), field('model', l10n.ffeColModel)]),
          row([
            TextField(
              key: const Key('ffe.field.qty'),
              controller: _qty,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l10n.ffeColQty),
              onChanged: (_) => setState(() {}),
            ),
            field('unit', l10n.ffeColUnit),
          ]),
          const SizedBox(height: 8),
          row([
            TextField(
              key: const Key('ffe.field.budget'),
              controller: _budget,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l10n.ffeColBudgetRate, prefixText: '₹ '),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              key: const Key('ffe.field.actual'),
              controller: _actual,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l10n.ffeColActualRate, prefixText: '₹ '),
              onChanged: (_) => setState(() {}),
            ),
          ]),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: vendors.any((v) => v.id == _vendor) ? _vendor : null,
            decoration: InputDecoration(labelText: l10n.ffeColVendor),
            items: [
              DropdownMenuItem(value: null, child: Text(l10n.requestNoVendor)),
              for (final v in vendors) DropdownMenuItem(value: v.id, child: Text(v.name)),
            ],
            onChanged: (v) => setState(() => _vendor = v),
          ),
          const SizedBox(height: 8),
          field('notes', l10n.requestRemarks),
          Row(children: [
            OutlinedButton.icon(
              key: const Key('ffe.image'),
              onPressed: _busy ? null : _pickImage,
              icon: const Icon(Icons.image_outlined),
              label: Text(_image == null ? l10n.ffeAddImage : l10n.ffeReplaceImage),
            ),
            if (_image != null) ...[
              const SizedBox(width: 8),
              const Icon(Icons.check_circle_outline, size: 18),
              TextButton(onPressed: () => setState(() => _image = null), child: Text(l10n.actionRemove)),
            ],
          ]),
          if (activities.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(l10n.ffeLinkedActivities, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in activities)
                FilterChip(
                  label: Text('${a.code}. ${a.name}'),
                  selected: _activities.contains(a.id),
                  onSelected: (v) => setState(() => v ? _activities.add(a.id) : _activities.remove(a.id)),
                ),
            ]),
          ],
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.actionCancel)),
            const SizedBox(width: 8),
            FilledButton(key: const Key('ffe.save'), onPressed: _valid && !_busy ? _save : null, child: Text(l10n.actionSave)),
          ]),
        ]),
      ),
    );
  }
}
