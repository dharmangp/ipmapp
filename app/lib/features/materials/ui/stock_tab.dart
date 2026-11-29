import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/money/quantity.dart';
import '../../../l10n/app_localizations.dart';
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../data/materials_repository.dart';
import '../models/catalog.dart';
import '../models/stock.dart';
import '../state/materials_providers.dart';
import 'materials_helpers.dart';
import 'materials_labels.dart';

/// Locations the person can pick: active projects they can see, then active stores.
List<(StockLocation, String)> visibleLocations(WidgetRef ref, String firmId) => [
      for (final p in ref.watch(projectsListProvider(firmId)).value ?? const [])
        if (p.status.usesSlot) (StockLocation.project(p.id), p.name),
      for (final s in ref.watch(storesProvider(firmId)).value ?? const <Store>[])
        if (s.active) (StockLocation.store(s.id), s.name),
    ];

/// Stock at one site or store: levels with low flags and a watch star, a per-item timeline, adjustments,
/// minimums and transfers. With [lockedLocation] the location cannot be changed (project Materials tab).
class StockTab extends ConsumerStatefulWidget {
  const StockTab({super.key, this.lockedLocation});

  final StockLocation? lockedLocation;

  @override
  ConsumerState<StockTab> createState() => _StockTabState();
}

class _StockTabState extends ConsumerState<StockTab> {
  StockLocation? _picked;

  Future<void> _adjust(StockLocation loc, StockLevel level) async {
    final result = await showModalBottomSheet<(StockMoveKind, num, String)>(
        context: context, isScrollControlled: true, builder: (_) => _AdjustSheet(level: level));
    if (result == null || !mounted) return;
    await runMaterialsAction(
      context,
      () => ref.read(materialsRepositoryProvider).adjustStock(loc, level.itemId, result.$1, result.$2, result.$3),
      onError: (c) => c == AppErrorCode.insufficientStock ? AppLocalizations.of(context).errorInsufficientStockAt(_name(loc)) : null,
      after: () => refreshStock(ref),
    );
  }

  Future<void> _setMinimum(StockLocation loc, StockLevel level) async {
    final l10n = AppLocalizations.of(context);
    final c = TextEditingController(text: level.minQty == null ? '' : formatQty(level.minQty!, '').trim().replaceAll(',', ''));
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.stockSetMinimumFor(level.name)),
        content: TextField(
          key: const Key('minimum.qty'),
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.stockMinimum, suffixText: level.unit, helperText: l10n.stockMinimumHelp),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.actionCancel)),
          FilledButton(key: const Key('minimum.save'), onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(l10n.actionSave)),
        ],
      ),
    );
    if (value == null || !mounted) return;
    final min = value.isEmpty ? null : (value == '0' ? 0 : parseQty(value));
    if (value.isNotEmpty && min == null) return;
    await runMaterialsAction(context, () => ref.read(materialsRepositoryProvider).setStockThreshold(loc, level.itemId, min),
        after: () => refreshStock(ref));
  }

  Future<void> _transfer(String firmId, StockLocation from, List<StockLevel> levels) async {
    final result = await showModalBottomSheet<(StockLocation, List<TransferLineInput>, String?)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TransferSheet(
        from: from,
        levels: levels,
        destinations: [for (final l in visibleLocations(ref, firmId)) if (l.$1 != from) l],
      ),
    );
    if (result == null || !mounted) return;
    await runMaterialsAction(
        context, () => ref.read(materialsRepositoryProvider).createTransfer(firmId, from, result.$1, result.$2, result.$3),
        after: () => refreshStock(ref));
  }

  Future<void> _addItem(String firmId, StockLocation loc) async {
    final catalog = await ref.read(catalogProvider(firmId).future);
    if (!mounted) return;
    final result = await showDialog<(CatalogItem, bool)>(context: context, builder: (_) => _AddItemDialog(items: catalog));
    if (result == null || !mounted) return;
    final level = StockLevel(itemId: result.$1.id, name: result.$1.name, unit: result.$1.unit, qty: 0, low: false);
    if (result.$2) {
      await _adjust(loc, level);
    } else {
      await _setMinimum(loc, level);
    }
  }

  void _timeline(StockLocation loc, StockLevel level) {
    showModalBottomSheet<void>(
        context: context, isScrollControlled: true, builder: (_) => _TimelineSheet(level: level, location: loc));
  }

  String _name(StockLocation loc) {
    final firmId = activeFirmId(ref);
    if (firmId == null) return '';
    return visibleLocations(ref, firmId).where((l) => l.$1 == loc).map((l) => l.$2).firstOrNull ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final locations = visibleLocations(ref, firmId);
    final loc = widget.lockedLocation ?? _picked ?? locations.firstOrNull?.$1;
    final canAdjust = ref.watch(myPermissionProvider('stock.adjust')).value ?? false;
    final canTransfer = canAdjust || (ref.watch(myPermissionProvider('materials.request')).value ?? false);
    final watched = ref.watch(watchedItemIdsProvider(firmId)).value ?? const <String>{};
    final mostOrdered = ref.watch(mostOrderedProvider(firmId)).value ?? const [];

    if (loc == null) return Center(child: Text(l10n.stockNoLocations));
    final levels = ref.watch(stockLevelsProvider(loc));
    final transfers = [
      for (final t in ref.watch(transfersProvider(firmId)).value ?? const <TransferSummary>[])
        if ((t.from == loc || t.to == loc) && (t.status == TransferStatus.requested || t.status == TransferStatus.pickedUp)) t,
    ];

    return RefreshIndicator(
      onRefresh: () async => refreshStock(ref),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        if (widget.lockedLocation == null)
          DropdownButtonFormField<String>(
            key: const Key('stock.location'),
            isExpanded: true,
            initialValue: locations.any((l) => l.$1 == loc) ? loc.key : null,
            decoration: InputDecoration(labelText: l10n.stockLocation),
            items: [for (final l in locations) DropdownMenuItem(value: l.$1.key, child: Text(l.$2, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() => _picked = v == null ? null : StockLocation.fromKey(v)),
          ),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
          if (canAdjust)
            OutlinedButton.icon(
              key: const Key('stock.addItem'),
              onPressed: () => _addItem(firmId, loc),
              icon: const Icon(Icons.add),
              label: Text(l10n.stockAddItem),
            ),
          if (canTransfer)
            OutlinedButton.icon(
              key: const Key('stock.transfer'),
              onPressed: () => _transfer(firmId, loc, levels.value ?? const []),
              icon: const Icon(Icons.local_shipping_outlined),
              label: Text(l10n.stockTransfer),
            ),
        ]),
        asyncBody(context, levels, (rows) {
          if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.stockEmpty));
          return Column(children: [
            for (final s in rows)
              Card(
                key: Key('stock.item.${s.itemId}'),
                child: ListTile(
                  onTap: () => _timeline(loc, s),
                  title: Text(s.name),
                  subtitle: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(formatQty(s.qty, s.unit)),
                    if (s.minQty != null) Text(l10n.stockMinShort(formatQty(s.minQty!, s.unit))),
                    if (s.low)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(l10n.stockLow),
                        labelStyle: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                        backgroundColor: Theme.of(context).colorScheme.errorContainer,
                      ),
                  ]),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      key: Key('stock.watch.${s.itemId}'),
                      tooltip: l10n.stockWatch,
                      icon: Icon(watched.contains(s.itemId) ? Icons.star : Icons.star_border),
                      onPressed: () => runMaterialsAction(context,
                          () => ref.read(materialsRepositoryProvider).setStockWatch(s.itemId, !watched.contains(s.itemId)),
                          after: () => refreshStock(ref)),
                    ),
                    if (canAdjust) ...[
                      IconButton(
                        key: Key('stock.adjust.${s.itemId}'),
                        tooltip: l10n.stockAdjust,
                        icon: const Icon(Icons.tune),
                        onPressed: () => _adjust(loc, s),
                      ),
                      IconButton(
                        key: Key('stock.min.${s.itemId}'),
                        tooltip: l10n.stockSetMinimum,
                        icon: const Icon(Icons.low_priority),
                        onPressed: () => _setMinimum(loc, s),
                      ),
                    ],
                  ]),
                ),
              ),
          ]);
        }, onRetry: () => ref.invalidate(stockLevelsProvider(loc))),
        if (transfers.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l10n.stockTransfers, style: Theme.of(context).textTheme.titleMedium),
          for (final t in transfers)
            Card(
              child: ListTile(
                title: Text('${t.displayNumber} · ${t.fromName} → ${t.toName}'),
                subtitle: Text('${transferStatusLabel(l10n, t.status)} · ${l10n.requestLineCount(t.lineCount)}'),
                trailing: Wrap(spacing: 4, children: [
                  if (t.status == TransferStatus.requested) ...[
                    TextButton(
                      key: Key('transfer.pickup.${t.id}'),
                      onPressed: () => runMaterialsAction(context, () => ref.read(materialsRepositoryProvider).pickupTransfer(t.id),
                          onError: (c) => c == AppErrorCode.insufficientStock ? l10n.errorInsufficientStockAt(t.fromName) : null,
                          after: () => refreshStock(ref)),
                      child: Text(l10n.requestPickedUp),
                    ),
                    TextButton(
                      key: Key('transfer.cancel.${t.id}'),
                      onPressed: () => runMaterialsAction(context, () => ref.read(materialsRepositoryProvider).cancelTransfer(t.id),
                          after: () => refreshStock(ref)),
                      child: Text(l10n.actionCancel),
                    ),
                  ],
                  if (t.status == TransferStatus.pickedUp)
                    TextButton(
                      key: Key('transfer.receive.${t.id}'),
                      onPressed: () => runMaterialsAction(context, () => ref.read(materialsRepositoryProvider).receiveTransfer(t.id),
                          after: () => refreshStock(ref)),
                      child: Text(l10n.stockReceived),
                    ),
                ]),
              ),
            ),
        ],
        if (mostOrdered.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l10n.stockSuggested, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in mostOrdered) Chip(label: Text('${m.name} · ${l10n.stockOrderCount(m.orderCount)}')),
          ]),
        ],
      ]),
    );
  }
}

/// Pick a catalogue item, then add stock for it or set its minimum. Pops (item, addStock).
class _AddItemDialog extends StatefulWidget {
  const _AddItemDialog({required this.items});

  final List<CatalogItem> items;

  @override
  State<_AddItemDialog> createState() => _AddItemDialogState();
}

class _AddItemDialogState extends State<_AddItemDialog> {
  CatalogItem? _item;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.stockAddItem),
      content: SizedBox(
        width: 420,
        child: DropdownButtonFormField<String>(
          key: const Key('addItem.pick'),
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.stockAddItemPick),
          items: [
            for (final i in widget.items)
              DropdownMenuItem(value: i.id, child: Text('${i.name} · ${i.unit}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _item = widget.items.firstWhere((i) => i.id == v)),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
        OutlinedButton(
          key: const Key('addItem.minimum'),
          onPressed: _item == null ? null : () => Navigator.pop(context, (_item!, false)),
          child: Text(l10n.stockSetMinimum),
        ),
        FilledButton(
          key: const Key('addItem.adjust'),
          onPressed: _item == null ? null : () => Navigator.pop(context, (_item!, true)),
          child: Text(l10n.stockAddStock),
        ),
      ],
    );
  }
}

class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet({required this.level});

  final StockLevel level;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  StockMoveKind _kind = StockMoveKind.adjustment;
  final _qty = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    super.dispose();
  }

  num? get _value {
    final t = _qty.text.trim();
    if (_kind == StockMoveKind.adjustment && t.startsWith('-')) {
      final v = parseQty(t.substring(1));
      return v == null ? null : -v;
    }
    return parseQty(t);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ok = _value != null && _reason.text.trim().isNotEmpty;
    final presets = [l10n.disposalDump, l10n.disposalScrap, l10n.disposalLandfill];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.stockAdjustTitle(widget.level.name), style: Theme.of(context).textTheme.titleLarge),
        Text(l10n.stockNow(formatQty(widget.level.qty, widget.level.unit))),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final k in const [StockMoveKind.adjustment, StockMoveKind.disposal, StockMoveKind.returnIn])
            ChoiceChip(
              key: Key('adjust.kind.${k.db}'),
              label: Text(moveKindLabel(l10n, k)),
              selected: _kind == k,
              onSelected: (_) => setState(() => _kind = k),
            ),
        ]),
        const SizedBox(height: 8),
        TextField(
          key: const Key('adjust.qty'),
          controller: _qty,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: InputDecoration(
            labelText: l10n.requestQty,
            suffixText: widget.level.unit,
            helperText: _kind == StockMoveKind.adjustment ? l10n.stockAdjustHelp : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        if (_kind == StockMoveKind.disposal)
          Wrap(spacing: 8, children: [
            for (final p in presets)
              ActionChip(label: Text(p), onPressed: () => setState(() => _reason.text = p)),
          ]),
        TextField(
          key: const Key('adjust.reason'),
          controller: _reason,
          decoration: InputDecoration(labelText: l10n.stockReason),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('adjust.save'),
            onPressed: ok ? () => Navigator.pop(context, (_kind, _value!, _reason.text.trim())) : null,
            child: Text(l10n.actionSave),
          ),
        ]),
      ]),
    );
  }
}

class _TransferSheet extends StatefulWidget {
  const _TransferSheet({required this.from, required this.levels, required this.destinations});

  final StockLocation from;
  final List<StockLevel> levels;
  final List<(StockLocation, String)> destinations;

  @override
  State<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends State<_TransferSheet> {
  StockLocation? _to;
  final _qty = <String, TextEditingController>{};
  final _notes = TextEditingController();

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    _notes.dispose();
    super.dispose();
  }

  List<TransferLineInput> get _lines => [
        for (final s in widget.levels)
          if (parseQty(_qty[s.itemId]?.text ?? '') != null) (itemId: s.itemId, qty: parseQty(_qty[s.itemId]!.text)!),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ok = _to != null && _lines.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.stockTransfer, style: Theme.of(context).textTheme.titleLarge),
          DropdownButtonFormField<String>(
            key: const Key('transfer.to'),
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.stockTransferTo),
            items: [for (final d in widget.destinations) DropdownMenuItem(value: d.$1.key, child: Text(d.$2))],
            onChanged: (v) => setState(() => _to = v == null ? null : StockLocation.fromKey(v)),
          ),
          const SizedBox(height: 8),
          for (final s in widget.levels.where((s) => s.qty > 0))
            Row(children: [
              Expanded(child: Text('${s.name} (${formatQty(s.qty, s.unit)})')),
              SizedBox(
                width: 110,
                child: TextField(
                  key: Key('transfer.qty.${s.itemId}'),
                  controller: _qty.putIfAbsent(s.itemId, TextEditingController.new),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(suffixText: s.unit),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
          TextField(controller: _notes, decoration: InputDecoration(labelText: l10n.requestRemarks)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('transfer.confirm'),
              onPressed: ok
                  ? () => Navigator.pop(context, (_to!, _lines, _notes.text.trim().isEmpty ? null : _notes.text.trim()))
                  : null,
              child: Text(l10n.actionSave),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _TimelineSheet extends ConsumerWidget {
  const _TimelineSheet({required this.level, required this.location});

  final StockLevel level;
  final StockLocation location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final date = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    final entries = ref.watch(itemTimelineProvider((level.itemId, location)));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.stockTimelineTitle(level.name), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Flexible(
            child: asyncBody(context, entries, (rows) {
              if (rows.isEmpty) return Text(l10n.stockEmpty);
              return ListView(shrinkWrap: true, children: [
                for (final e in rows)
                  ListTile(
                    dense: true,
                    title: Text([moveKindLabel(l10n, e.kind), if (e.ref != null) e.ref!].join(' · ')),
                    subtitle: Text([
                      date.format(e.at),
                      if (e.byName != null) e.byName!,
                    ].join(' · ')),
                    leading: Text('${e.qty > 0 ? '+' : '−'}${formatQty(e.qty.abs(), level.unit)}'),
                    trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(formatQty(e.balance, level.unit)),
                      if (e.reason != null) Text(e.reason!, style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  ),
              ]);
            }),
          ),
        ]),
      ),
    );
  }
}
