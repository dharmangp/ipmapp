import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/import/column_mapping_page.dart';
import '../../../core/import/xlsx_import.dart';
import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../projects/logic/pickers.dart';
import '../../team/state/team_providers.dart';
import '../data/materials_repository.dart';
import '../models/catalog.dart';
import '../state/materials_providers.dart';
import 'materials_helpers.dart';

/// The firm's item catalogue: search, add/edit, Excel import and duplicate merge (with catalog.manage).
class CatalogueTab extends ConsumerStatefulWidget {
  const CatalogueTab({super.key});

  @override
  ConsumerState<CatalogueTab> createState() => _CatalogueTabState();
}

class _CatalogueTabState extends ConsumerState<CatalogueTab> {
  String _query = '';

  List<TargetField> _fields(AppLocalizations l10n) => [
        TargetField(key: 'name', label: l10n.itemName, required: true, synonyms: const ['item name', 'item', 'description', 'material', 'particulars']),
        TargetField(key: 'unit', label: l10n.itemUnit, required: true, synonyms: const ['uom', 'units', 'unit of measure']),
        TargetField(key: 'code', label: l10n.itemCode, synonyms: const ['item code', 'sku', 'code no']),
        TargetField(key: 'brand', label: l10n.itemBrand, synonyms: const ['make', 'manufacturer']),
        TargetField(key: 'size', label: l10n.itemSize, synonyms: const ['dimension', 'spec']),
        TargetField(key: 'colour', label: l10n.itemColour, synonyms: const ['color', 'shade']),
        TargetField(key: 'category', label: l10n.itemCategory, synonyms: const ['group', 'type']),
        TargetField(key: 'rate', label: l10n.itemRate, synonyms: const ['price', 'unit rate', 'rate (rs)', 'mrp']),
      ];

  Future<void> _import(String firmId) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final file = await ref.read(pickersProvider).spreadsheet();
    if (file == null || !mounted) return;
    final rows = await Navigator.of(context).push<List<Map<String, String>>>(MaterialPageRoute(
      builder: (ctx) => ColumnMappingPage(
        purpose: 'catalog',
        fields: _fields(l10n),
        bytes: file.bytes,
        onDone: (rows) => Navigator.of(ctx).pop(rows),
      ),
    ));
    if (rows == null || !mounted) return;
    final items = [
      for (final r in rows)
        {
          ...{for (final e in r.entries) if (e.key != 'rate' && e.value.isNotEmpty) e.key: e.value},
          if (rupeesToPaise(r['rate'] ?? '') != null) 'default_rate_paise': rupeesToPaise(r['rate']!),
        },
    ];
    final n = await runMaterialsAction(context, () => ref.read(materialsRepositoryProvider).importCatalogItems(firmId, items),
        after: () => ref.invalidate(catalogProvider(firmId)));
    if (n != null) messenger.showSnackBar(SnackBar(content: Text(l10n.importDone(n))));
  }

  Future<void> _edit(String firmId, [CatalogItem? item]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CatalogItemSheet(firmId: firmId, item: item),
    );
    if (saved == true) ref.invalidate(catalogProvider(firmId));
  }

  Future<void> _merge(String firmId, List<CatalogItem> items) async {
    final result = await showDialog<(String, List<String>)>(context: context, builder: (_) => _MergeDialog(items: items));
    if (result == null || !mounted) return;
    await runMaterialsAction(context, () => ref.read(materialsRepositoryProvider).mergeCatalogItems(result.$1, result.$2),
        after: () {
      ref.invalidate(catalogProvider(firmId));
      refreshStock(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final canManage = ref.watch(myPermissionProvider('catalog.manage')).value ?? false;
    final catalog = ref.watch(catalogProvider(firmId));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 320,
            child: TextField(
              key: const Key('catalogue.search'),
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: l10n.catalogueSearchHint),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          if (canManage) ...[
            FilledButton.icon(
              key: const Key('catalogue.add'),
              onPressed: () => _edit(firmId),
              icon: const Icon(Icons.add),
              label: Text(l10n.catalogueAdd),
            ),
            OutlinedButton.icon(
              key: const Key('catalogue.import'),
              onPressed: () => _import(firmId),
              icon: const Icon(Icons.upload_file_outlined),
              label: Text(l10n.importTitle),
            ),
            OutlinedButton.icon(
              key: const Key('catalogue.merge'),
              onPressed: () => _merge(firmId, catalog.value ?? const []),
              icon: const Icon(Icons.merge_type),
              label: Text(l10n.catalogueMerge),
            ),
          ],
        ]),
      ),
      Expanded(
        child: asyncBody(context, catalog, (items) {
          final shown = items.where((i) => i.matches(_query)).toList();
          if (shown.isEmpty) return Center(child: Text(l10n.catalogueEmpty));
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 32),
            itemCount: shown.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final it = shown[i];
              return ListTile(
                key: ValueKey('catalogue.item.${it.id}'),
                title: Text(it.name),
                subtitle: Text([if (it.code != null) it.code!, if (it.details.isNotEmpty) it.details, it.unit].join(' · ')),
                trailing: it.defaultRatePaise == null ? null : Text('${formatInr(it.defaultRatePaise!)}/${it.unit}'),
                onTap: canManage ? () => _edit(firmId, it) : null,
              );
            },
          );
        }, onRetry: () => ref.invalidate(catalogProvider(firmId))),
      ),
    ]);
  }
}

/// Add or edit one catalogue item. Pops true when saved.
class CatalogItemSheet extends ConsumerStatefulWidget {
  const CatalogItemSheet({super.key, required this.firmId, this.item});

  final String firmId;
  final CatalogItem? item;

  @override
  ConsumerState<CatalogItemSheet> createState() => _CatalogItemSheetState();
}

class _CatalogItemSheetState extends ConsumerState<CatalogItemSheet> {
  late final _c = {
    for (final k in ['name', 'unit', 'code', 'brand', 'size', 'colour', 'category'])
      k: TextEditingController(text: widget.item?.toJson()[k] as String? ?? ''),
  };
  late final _rate = TextEditingController(
      text: widget.item?.defaultRatePaise == null ? '' : (widget.item!.defaultRatePaise! / 100).toStringAsFixed(2).replaceAll('.00', ''));
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _rate.dispose();
    super.dispose();
  }

  bool get _valid =>
      _c['name']!.text.trim().isNotEmpty &&
      _c['unit']!.text.trim().isNotEmpty &&
      (_rate.text.trim().isEmpty || rupeesToPaise(_rate.text) != null);

  Future<void> _save() async {
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final item = <String, dynamic>{
      if (widget.item != null) 'id': widget.item!.id,
      for (final e in _c.entries) e.key: e.value.text.trim(),
      'default_rate_paise': rupeesToPaise(_rate.text),
    };
    final id = await runMaterialsAction(
        context, () => ref.read(materialsRepositoryProvider).upsertCatalogItem(widget.firmId, item));
    if (!mounted) return;
    setState(() => _saving = false);
    if (id != null) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget field(String k, String label) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            key: Key('item.$k'),
            controller: _c[k],
            decoration: InputDecoration(labelText: label),
            onChanged: (_) => setState(() {}),
          ),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.item == null ? l10n.catalogueItemNew : l10n.catalogueItemEdit,
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          field('name', '${l10n.itemName} *'),
          field('unit', '${l10n.itemUnit} *'),
          field('code', l10n.itemCode),
          field('brand', l10n.itemBrand),
          field('size', l10n.itemSize),
          field('colour', l10n.itemColour),
          field('category', l10n.itemCategory),
          TextField(
            key: const Key('item.rate'),
            controller: _rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.itemRate, prefixText: '₹ '),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.actionCancel)),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('item.save'),
              onPressed: _valid && !_saving ? _save : null,
              child: Text(l10n.actionSave),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Pick the item to keep and tick its duplicates. Pops (keepId, mergeIds).
class _MergeDialog extends StatefulWidget {
  const _MergeDialog({required this.items});

  final List<CatalogItem> items;

  @override
  State<_MergeDialog> createState() => _MergeDialogState();
}

class _MergeDialogState extends State<_MergeDialog> {
  String? _keep;
  final _take = <String>{};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ok = _keep != null && _take.isNotEmpty;
    final keepUnit = widget.items.where((i) => i.id == _keep).map((i) => i.unit.toLowerCase()).firstOrNull;
    return AlertDialog(
      title: Text(l10n.catalogueMerge),
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l10n.catalogueMergeHelp),
          const SizedBox(height: 8),
          Row(children: [
            SizedBox(width: 48, child: Text(l10n.catalogueMergeKeep, style: Theme.of(context).textTheme.labelSmall)),
            SizedBox(width: 48, child: Text(l10n.catalogueMergeTake, style: Theme.of(context).textTheme.labelSmall)),
          ]),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final it in widget.items)
                Row(children: [
                  SizedBox(
                    width: 48,
                    child: IconButton(
                      key: Key('merge.keep.${it.id}'),
                      icon: Icon(_keep == it.id ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                      onPressed: () => setState(() {
                        _keep = it.id;
                        _take.removeWhere((id) => id == it.id ||
                            widget.items.firstWhere((x) => x.id == id).unit.toLowerCase() != it.unit.toLowerCase());
                      }),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: Checkbox(
                      key: Key('merge.take.${it.id}'),
                      value: _take.contains(it.id),
                      onChanged: _keep == it.id || (keepUnit != null && it.unit.toLowerCase() != keepUnit)
                          ? null
                          : (v) => setState(() => v == true ? _take.add(it.id) : _take.remove(it.id)),
                    ),
                  ),
                  Expanded(child: Text([it.name, if (it.details.isNotEmpty) it.details, it.unit].join(' · '))),
                ]),
            ]),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('merge.confirm'),
          onPressed: ok ? () => Navigator.of(context).pop((_keep!, _take.toList())) : null,
          child: Text(l10n.catalogueMergeConfirm),
        ),
      ],
    );
  }
}
