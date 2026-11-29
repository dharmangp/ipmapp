import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/import/column_mapping_page.dart';
import '../../../core/import/xlsx_import.dart';
import '../../../core/money/money.dart';
import '../../../core/money/quantity.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/data/materials_repository.dart';
import '../../materials/state/materials_providers.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/models/project.dart';
import '../data/ffe_repository.dart';
import '../logic/ffe_export.dart';
import '../models/ffe_item.dart';
import 'ffe_item_sheet.dart';
import 'ffe_labels.dart';

/// The project's FF&E schedule, room by room: filters, budget vs actual, add/edit, status moves, one-step
/// ordering of approved bought lines, Excel import/export and PDF.
class FfeTab extends ConsumerStatefulWidget {
  const FfeTab({super.key, required this.project});

  final ProjectDetail project;

  @override
  ConsumerState<FfeTab> createState() => _FfeTabState();
}

class _FfeTabState extends ConsumerState<FfeTab> {
  FfeCategory? _category;
  FfeStatus? _status;
  bool _selecting = false;
  final _selected = <String>{};

  ProjectDetail get p => widget.project;

  void _refresh() {
    ref.invalidate(ffeListProvider(p.id));
    ref.invalidate(ffeSummaryProvider(p.id));
  }

  Future<void> _edit(List<FfeItem> all, [FfeItem? item]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FfeItemSheet(project: p, item: item, rooms: {for (final f in all) f.room}.toList()),
    );
    if (saved == true) _refresh();
  }

  Future<void> _setStatus(FfeItem f, FfeStatus s) =>
      runMaterialsAction(context, () => ref.read(ffeRepositoryProvider).setFfeStatus(f.id, s), after: _refresh);

  Future<void> _delete(FfeItem f) async {
    final l10n = AppLocalizations.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.ffeDeleteTitle(f.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.actionDelete)),
        ],
      ),
    );
    if (yes == true && mounted) {
      await runMaterialsAction(context, () => ref.read(ffeRepositoryProvider).deleteFfeItem(f.id), after: _refresh);
    }
  }

  Future<void> _order() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final ids = _selected.toList();
    final requestId = await runMaterialsAction(context, () => ref.read(ffeRepositoryProvider).orderFfeItems(ids), after: () {
      _refresh();
      refreshRequests(ref);
    });
    if (requestId == null || !mounted) return;
    setState(() {
      _selecting = false;
      _selected.clear();
    });
    try {
      final r = await ref.read(materialsRepositoryProvider).getMaterialRequest(requestId);
      messenger.showSnackBar(SnackBar(
        content: Text(l10n.ffeOrdered(r.displayNumber)),
        action: SnackBarAction(label: l10n.actionOpen, onPressed: () => router.go('/materials/requests/$requestId')),
      ));
    } catch (_) {
      // The draft exists; it shows in the request list.
    }
  }

  Future<void> _import() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final file = await ref.read(pickersProvider).spreadsheet();
    if (file == null || !mounted) return;
    final rows = await Navigator.of(context).push<List<Map<String, String>>>(MaterialPageRoute(
      builder: (ctx) => ColumnMappingPage(
        purpose: 'ffe',
        bytes: file.bytes,
        onDone: (rows) => Navigator.of(ctx).pop(rows),
        fields: [
          TargetField(key: 'room', label: l10n.ffeColRoom, required: true, synonyms: const ['area', 'space', 'location']),
          TargetField(key: 'name', label: l10n.ffeColItem, required: true, synonyms: const ['item', 'description', 'product', 'name']),
          TargetField(key: 'category', label: l10n.ffeColCategory, synonyms: const ['type', 'group']),
          TargetField(key: 'size', label: l10n.ffeColSize, synonyms: const ['dimension', 'dimensions']),
          TargetField(key: 'material', label: l10n.ffeColMaterial),
          TargetField(key: 'finish', label: l10n.ffeColFinish),
          TargetField(key: 'colour_code', label: l10n.ffeColColour, synonyms: const ['colour', 'color', 'shade']),
          TargetField(key: 'brand', label: l10n.ffeColBrand, synonyms: const ['make']),
          TargetField(key: 'model', label: l10n.ffeColModel, synonyms: const ['model no', 'code']),
          TargetField(key: 'qty', label: l10n.ffeColQty, synonyms: const ['quantity', 'nos']),
          TargetField(key: 'unit', label: l10n.ffeColUnit, synonyms: const ['uom']),
          TargetField(key: 'supply_mode', label: l10n.ffeColSupply, synonyms: const ['supply', 'scope', 'supplied by']),
          TargetField(key: 'budget_rate', label: l10n.ffeColBudgetRate, synonyms: const ['rate', 'budget', 'price']),
        ],
      ),
    ));
    if (rows == null || !mounted) return;
    final n = await runMaterialsAction(
        context, () => ref.read(ffeRepositoryProvider).importFfeItems(p.id, [for (final r in rows) ffeImportRow(r)]),
        after: _refresh);
    if (n != null) messenger.showSnackBar(SnackBar(content: Text(l10n.importDone(n))));
  }

  Future<void> _exportXlsx(List<FfeItem> items) async {
    final l10n = AppLocalizations.of(context);
    await runMaterialsAction(context, () => ref.read(pickersProvider).saveFile(
        '${p.name} FF&E.xlsx', ffeToXlsx(l10n, items), 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'));
  }

  Future<void> _exportPdf(List<FfeItem> items, String? room) async {
    final l10n = AppLocalizations.of(context);
    final pickers = ref.read(pickersProvider);
    await runMaterialsAction(context, () async {
      final bytes = await ffeToPdf(l10n, p.name, items, room: room);
      return pickers.saveFile('${p.name} FF&E${room == null ? '' : ' – $room'}.pdf', bytes, 'application/pdf');
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = ref.watch(ffeListProvider(p.id));
    final canEdit = ref.watch(canEditFfeProvider(p.id)).value ?? false;
    final summary = ref.watch(ffeSummaryProvider(p.id)).value ?? const [];
    final all = items.value ?? const <FfeItem>[];
    final rooms = <String, List<FfeItem>>{};
    for (final f in all) {
      rooms.putIfAbsent(f.room, () => []).add(f);
    }

    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (canEdit) ...[
            FilledButton.icon(
                key: const Key('ffe.add'), onPressed: () => _edit(all), icon: const Icon(Icons.add), label: Text(l10n.ffeAdd)),
            OutlinedButton.icon(
                key: const Key('ffe.import'),
                onPressed: _import,
                icon: const Icon(Icons.upload_file_outlined),
                label: Text(l10n.importTitle)),
            OutlinedButton.icon(
              key: const Key('ffe.select'),
              onPressed: () => setState(() {
                _selecting = !_selecting;
                _selected.clear();
              }),
              icon: Icon(_selecting ? Icons.close : Icons.checklist),
              label: Text(_selecting ? l10n.actionCancel : l10n.ffeSelectToOrder),
            ),
          ],
          OutlinedButton.icon(
            key: const Key('ffe.exportXlsx'),
            onPressed: all.isEmpty ? null : () => _exportXlsx(all),
            icon: const Icon(Icons.grid_on_outlined),
            label: Text(l10n.ffeExportExcel),
          ),
          PopupMenuButton<String?>(
            key: const Key('ffe.pdf'),
            enabled: all.isNotEmpty,
            onSelected: (room) => _exportPdf(all, room == '' ? null : room),
            itemBuilder: (_) => [
              PopupMenuItem(value: '', child: Text(l10n.ffePdfWhole)),
              for (final r in rooms.keys) PopupMenuItem(value: r, child: Text(l10n.ffePdfRoom(r))),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.picture_as_pdf_outlined, size: 18),
                const SizedBox(width: 6),
                Text(l10n.ffePdf),
              ]),
            ),
          ),
        ]),
        if (_selecting) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(l10n.ffeSelectHelp)),
            FilledButton(
              key: const Key('ffe.order'),
              onPressed: _selected.isEmpty ? null : _order,
              child: Text(l10n.ffeOrderSelected(_selected.length)),
            ),
          ]),
        ],
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          ChoiceChip(
            key: const Key('ffe.cat.all'),
            label: Text(l10n.requestFilterAll),
            selected: _category == null,
            onSelected: (_) => setState(() => _category = null),
          ),
          for (final c in FfeCategory.values)
            ChoiceChip(
              key: Key('ffe.cat.${c.db}'),
              label: Text(ffeCategoryLabel(l10n, c)),
              selected: _category == c,
              onSelected: (_) => setState(() => _category = _category == c ? null : c),
            ),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in FfeStatus.values)
            FilterChip(
              key: Key('ffe.status.${s.db}'),
              label: Text(ffeStatusLabel(l10n, s)),
              selected: _status == s,
              onSelected: (_) => setState(() => _status = _status == s ? null : s),
            ),
        ]),
        if (summary.isNotEmpty && summary.every((r) => r.budgetPaise != null)) _SummaryCard(rows: summary),
        asyncBody(context, items, (_) {
          if (all.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.ffeEmpty));
          final children = <Widget>[];
          for (final e in rooms.entries) {
            final shown = [
              for (final f in e.value)
                if ((_category == null || f.category == _category) && (_status == null || f.status == _status)) f,
            ];
            if (shown.isEmpty) continue;
            final budget = e.value.fold<int>(0, (s, f) => s + f.budgetTotalPaise);
            final actual = e.value.fold<int>(0, (s, f) => s + f.actualTotalPaise);
            children.add(Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.key, style: Theme.of(context).textTheme.titleMedium),
                Text(e.value.any((f) => !f.canViewRates)
                    ? l10n.ffeRoomCount(e.value.length)
                    : [
                        l10n.ffeRoomSummary(e.value.length, formatInr(budget)),
                        if (actual > 0) l10n.ffeActualShort(formatInr(actual)),
                      ].join(' · ')),
              ]),
            ));
            for (final f in shown) {
              children.add(_ItemCard(
                item: f,
                canEdit: canEdit,
                selecting: _selecting,
                selected: _selected.contains(f.id),
                onSelect: (v) => setState(() => v ? _selected.add(f.id) : _selected.remove(f.id)),
                onEdit: () => _edit(all, f),
                onStatus: (s) => _setStatus(f, s),
                onDelete: () => _delete(f),
              ));
            }
          }
          if (children.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.ffeNoMatch));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        }, onRetry: _refresh),
      ]),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.rows});

  final List<FfeSummaryRow> rows;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final byCategory = <FfeCategory, (int, int)>{};
    for (final r in rows) {
      final v = byCategory[r.category] ?? (0, 0);
      byCategory[r.category] = (v.$1 + (r.budgetPaise ?? 0), v.$2 + (r.actualPaise ?? 0));
    }
    final budget = rows.fold<int>(0, (s, r) => s + (r.budgetPaise ?? 0));
    final actual = rows.fold<int>(0, (s, r) => s + (r.actualPaise ?? 0));
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        title: Text(l10n.ffeSummaryTitle),
        subtitle: Text('${l10n.ffeBudgetShort(formatInr(budget))} · ${l10n.ffeActualShort(formatInr(actual))}'),
        children: [
          for (final e in byCategory.entries)
            ListTile(
              dense: true,
              title: Text(ffeCategoryLabel(l10n, e.key)),
              trailing: Text('${formatInr(e.value.$1)} / ${formatInr(e.value.$2)}'),
            ),
        ],
      ),
    );
  }
}

class _ItemCard extends ConsumerWidget {
  const _ItemCard({
    required this.item,
    required this.canEdit,
    required this.selecting,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onStatus,
    required this.onDelete,
  });

  final FfeItem item;
  final bool canEdit;
  final bool selecting;
  final bool selected;
  final ValueChanged<bool> onSelect;
  final VoidCallback onEdit;
  final ValueChanged<FfeStatus> onStatus;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final f = item;
    final early = const [FfeStatus.specified, FfeStatus.awaitingApproval, FfeStatus.approved];
    final moves = [
      if (early.contains(f.status)) ...early.where((s) => s != f.status),
      if (f.status == FfeStatus.delivered) FfeStatus.installed,
    ];
    Widget? leading;
    if (selecting && f.orderable) {
      leading = Checkbox(key: Key('ffe.check.${f.id}'), value: selected, onChanged: (v) => onSelect(v ?? false));
    } else if (f.imagePath != null) {
      leading = SizedBox(
        width: 48,
        height: 48,
        child: FutureBuilder<String>(
          future: ref.read(materialsRepositoryProvider).signedUrl(f.imagePath!),
          builder: (_, s) => s.hasData
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.network(s.data!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.image_outlined)),
                )
              : const Icon(Icons.image_outlined),
        ),
      );
    }
    return Card(
      key: Key('ffe.item.${f.id}'),
      child: ListTile(
        leading: leading,
        title: Text(f.name),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (f.specLine.isNotEmpty) Text(f.specLine),
          Text([
            formatQty(f.qty, f.unit),
            ffeSupplyLabel(l10n, f.supplyMode),
            if (f.budgetRatePaise != null) l10n.ffeBudgetShort(formatInr(f.budgetTotalPaise)),
            if (f.requestNumber != null) 'MR-${f.requestNumber.toString().padLeft(4, '0')}',
          ].join(' · ')),
        ]),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Chip(visualDensity: VisualDensity.compact, label: Text(ffeStatusLabel(l10n, f.status))),
          if (canEdit && !selecting)
            PopupMenuButton<String>(
              key: Key('ffe.menu.${f.id}'),
              onSelected: (v) => switch (v) {
                'edit' => onEdit(),
                'delete' => onDelete(),
                _ => onStatus(FfeStatus.fromDb(v)),
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Text(l10n.requestEdit)),
                for (final s in moves) PopupMenuItem(value: s.db, child: Text(l10n.ffeMarkAs(ffeStatusLabel(l10n, s)))),
                if (early.contains(f.status)) PopupMenuItem(value: 'delete', child: Text(l10n.actionDelete)),
              ],
            ),
        ]),
        onTap: canEdit && !selecting ? onEdit : null,
      ),
    );
  }
}
