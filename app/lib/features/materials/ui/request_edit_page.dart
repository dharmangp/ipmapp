import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../core/money/quantity.dart';
import '../../../l10n/app_localizations.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../data/materials_repository.dart';
import '../models/catalog.dart';
import '../models/request.dart';
import '../models/stock.dart';
import '../state/materials_providers.dart';
import 'materials_helpers.dart';
import 'materials_labels.dart';

class _Line {
  _Line(this.item, {String qty = '', String? rate, this.ffeItemId, this.issuedTo})
      : qty = TextEditingController(text: qty),
        rate = TextEditingController(
            text: rate ?? (item.defaultRatePaise == null ? '' : _rupees(item.defaultRatePaise!)));

  final CatalogItem item;
  final TextEditingController qty;
  final TextEditingController rate;
  final String? ffeItemId;
  final String? issuedTo;

  static String _rupees(int paise) => paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

  num? get qtyValue => parseQty(qty.text);
  int? get rateValue => rate.text.trim().isEmpty ? 0 : rupeesToPaise(rate.text);
  bool get valid => qtyValue != null && rateValue != null;

  LineInput toInput() =>
      LineInput(itemId: item.id, qty: qtyValue!, ratePaise: rateValue!, issuedTo: issuedTo, ffeItemId: ffeItemId);

  void dispose() {
    qty.dispose();
    rate.dispose();
  }
}

/// Raise or edit a material request. People who may only send photo requests get a simpler form:
/// a photo (required), what is needed in words, and the urgency.
class RequestEditPage extends ConsumerStatefulWidget {
  const RequestEditPage({super.key, this.projectId, this.storeId, this.activityId, this.requestId});

  final String? projectId;
  final String? storeId;
  final String? activityId;

  /// Set to edit an existing draft (or a pending request, for approvers).
  final String? requestId;

  @override
  ConsumerState<RequestEditPage> createState() => _RequestEditPageState();
}

class _RequestEditPageState extends ConsumerState<RequestEditPage> {
  StockLocation? _location;
  RequestUrgency _urgency = RequestUrgency.normal;
  final _remarks = TextEditingController();
  final _lines = <_Line>[];
  final _photos = <PickedFile>[];
  Map<String, RecentOrder> _recent = {};
  bool _busy = false;
  bool _loadedExisting = false;
  RequestStatus? _existingStatus;
  bool _showRates = true;
  String _searchKey = '0';

  @override
  void initState() {
    super.initState();
    if (widget.projectId != null) {
      _location = StockLocation.project(widget.projectId!);
    } else if (widget.storeId != null) {
      _location = StockLocation.store(widget.storeId!);
    }
  }

  @override
  void dispose() {
    _remarks.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  void _loadExisting(MaterialRequest r, List<CatalogItem> catalog) {
    _loadedExisting = true;
    _existingStatus = r.status;
    _showRates = r.canViewRates;
    _location = r.location;
    _urgency = r.urgency;
    _remarks.text = r.remarks ?? '';
    for (final l in r.lines) {
      final item = catalog.firstWhere((c) => c.id == l.itemId,
          orElse: () => CatalogItem(id: l.itemId, name: l.itemName, unit: l.unit));
      _lines.add(_Line(item,
          qty: formatQty(l.qty, '').trim().replaceAll(',', ''),
          rate: l.ratePaise == null ? '' : _Line._rupees(l.ratePaise!),
          ffeItemId: l.ffeItemId,
          issuedTo: l.issuedTo));
    }
    _refreshRecent();
  }

  Future<void> _refreshRecent() async {
    final loc = _location;
    final ids = {for (final l in _lines) l.item.id}.toList();
    if (loc == null || ids.isEmpty) {
      if (mounted) setState(() => _recent = {});
      return;
    }
    try {
      final rows = await ref.read(materialsRepositoryProvider).recentItemOrders(loc, ids);
      if (mounted && loc == _location) setState(() => _recent = {for (final r in rows) r.itemId: r});
    } catch (_) {
      // The warning is a hint only; the form works without it.
    }
  }

  void _addItem(CatalogItem item) {
    setState(() {
      _lines.add(_Line(item));
      _searchKey = '${_lines.length}'; // clears the search field
    });
    _refreshRecent();
  }

  Future<void> _addPhotos() async {
    final picked = await ref.read(pickersProvider).photos(max: 10 - _photos.length);
    if (mounted) setState(() => _photos.addAll(picked));
  }

  Future<void> _save({required bool submit, required bool photoOnly}) async {
    final firmId = activeFirmId(ref);
    final loc = _location;
    if (firmId == null || loc == null) return;
    setState(() => _busy = true);
    final repo = ref.read(materialsRepositoryProvider);
    final router = GoRouter.of(context);
    final remarks = _remarks.text.trim().isEmpty ? null : _remarks.text.trim();
    final lines = [for (final l in _lines) l.toInput()];
    final id = await runMaterialsAction(context, () async {
      final String id;
      if (widget.requestId != null) {
        id = widget.requestId!;
        await repo.updateRequestDraft(id, _urgency, lines, remarks);
      } else {
        id = await repo.createMaterialRequest(
            firmId, loc, photoOnly ? RequestKind.photo : RequestKind.standard, _urgency, photoOnly ? const [] : lines, remarks,
            activityId: widget.activityId);
      }
      for (final p in _photos) {
        await repo.uploadRequestFile(firmId, id, p.bytes, p.name, p.mime, RequestFileKind.photo);
      }
      if (submit) await repo.submitRequest(id);
      return id;
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) {
      refreshRequests(ref, id);
      router.go('/materials/requests/$id');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final canRequest = ref.watch(myPermissionProvider('materials.request'));
    final canPhoto = ref.watch(myPermissionProvider('materials.photo_request')).value ?? false;
    if (canRequest.isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final photoOnly = !(canRequest.value ?? false) && canPhoto && widget.requestId == null;
    final catalog = ref.watch(catalogProvider(firmId)).value ?? const <CatalogItem>[];
    final projects = ref.watch(projectsListProvider(firmId)).value ?? const [];
    final stores = photoOnly ? const <Store>[] : ref.watch(storesProvider(firmId)).value ?? const <Store>[];

    if (widget.requestId != null && !_loadedExisting) {
      final existing = ref.watch(requestDetailProvider(widget.requestId!));
      if (existing.hasValue && catalog.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_loadedExisting) setState(() => _loadExisting(existing.value!, catalog));
        });
      }
    }

    final locations = <(StockLocation, String)>[
      for (final p in projects)
        if (p.status.usesSlot || StockLocation.project(p.id) == _location) (StockLocation.project(p.id), p.name),
      for (final s in stores)
        if (s.active || StockLocation.store(s.id) == _location) (StockLocation.store(s.id), s.name),
    ];
    final ready = _location != null &&
        !_busy &&
        (photoOnly ? _photos.isNotEmpty : _lines.isNotEmpty && _lines.every((l) => l.valid));
    final draftReady = _location != null && !_busy && _lines.every((l) => l.valid) && !photoOnly;

    return Scaffold(
      appBar: AppBar(title: Text(widget.requestId == null ? l10n.requestNewTitle : l10n.requestEditTitle)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(
          key: const Key('request.location'),
          isExpanded: true,
          initialValue: locations.any((l) => l.$1 == _location) ? _location!.key : null,
          decoration: InputDecoration(labelText: l10n.requestLocation),
          items: [
            for (final l in locations)
              DropdownMenuItem(
                value: l.$1.key,
                child: Row(children: [
                  Icon(l.$1.isProject ? Icons.architecture_outlined : Icons.warehouse_outlined, size: 18),
                  const SizedBox(width: 8),
                  Flexible(child: Text(l.$2, overflow: TextOverflow.ellipsis)),
                ]),
              ),
          ],
          onChanged: widget.requestId != null
              ? null
              : (v) {
                  setState(() => _location = v == null ? null : StockLocation.fromKey(v));
                  _refreshRecent();
                },
        ),
        const SizedBox(height: 16),
        Text(l10n.requestUrgency, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        SegmentedButton<RequestUrgency>(
          key: const Key('request.urgency'),
          segments: [
            for (final u in RequestUrgency.values) ButtonSegment(value: u, label: Text(urgencyLabel(l10n, u))),
          ],
          selected: {_urgency},
          onSelectionChanged: (s) => setState(() => _urgency = s.first),
        ),
        const SizedBox(height: 16),
        if (!photoOnly) ...[
          Text(l10n.requestItems, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (var i = 0; i < _lines.length; i++) _lineRow(l10n, i),
          Autocomplete<CatalogItem>(
            key: ValueKey('search-$_searchKey'),
            displayStringForOption: (c) => c.name,
            optionsBuilder: (v) => v.text.trim().isEmpty
                ? const Iterable<CatalogItem>.empty()
                : catalog.where((c) => c.matches(v.text)).take(20),
            onSelected: _addItem,
            fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
              key: const Key('request.itemSearch'),
              controller: controller,
              focusNode: focus,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.add), hintText: l10n.requestAddItem),
            ),
            optionsViewBuilder: (context, onSelected, options) => Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280, maxWidth: 520),
                  child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                    for (final c in options)
                      ListTile(
                        title: Text(c.name),
                        subtitle: Text([if (c.details.isNotEmpty) c.details, c.unit].join(' · ')),
                        onTap: () => onSelected(c),
                      ),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        TextField(
          key: const Key('request.remarks'),
          controller: _remarks,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(labelText: photoOnly ? l10n.requestWhatIsNeeded : l10n.requestRemarks),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Row(children: [
          OutlinedButton.icon(
            key: const Key('request.addPhotos'),
            onPressed: _busy || _photos.length >= 10 ? null : _addPhotos,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(photoOnly ? l10n.requestAddPhotoRequired : l10n.progressAddPhotos),
          ),
          const SizedBox(width: 12),
          if (_photos.isNotEmpty) Text(l10n.progressPhotosChosen(_photos.length)),
        ]),
        const SizedBox(height: 24),
        Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
          if (!photoOnly)
            OutlinedButton(
              key: const Key('request.saveDraft'),
              onPressed: draftReady ? () => _save(submit: false, photoOnly: photoOnly) : null,
              child: Text(l10n.requestSaveDraft),
            ),
          FilledButton(
            key: const Key('request.submit'),
            onPressed: ready ? () => _save(submit: _canSubmit, photoOnly: photoOnly) : null,
            child: Text(_canSubmit ? l10n.requestSubmit : l10n.actionSave),
          ),
        ]),
      ]),
    );
  }

  /// New requests and drafts are submitted; an approver editing a pending request only saves it.
  bool get _canSubmit => _existingStatus == null || _existingStatus == RequestStatus.draft;

  Widget _lineRow(AppLocalizations l10n, int i) {
    final l = _lines[i];
    final recent = _recent[l.item.id];
    final qtyError = l.qty.text.isNotEmpty && l.qtyValue == null;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.item.name, style: Theme.of(context).textTheme.titleSmall),
                if (l.item.details.isNotEmpty) Text(l.item.details, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            IconButton(
              key: Key('line.remove.$i'),
              icon: const Icon(Icons.close),
              tooltip: l10n.actionDelete,
              onPressed: () => setState(() {
                _lines.removeAt(i).dispose();
              }),
            ),
          ]),
          Row(children: [
            SizedBox(
              width: 130,
              child: TextField(
                key: Key('line.qty.$i'),
                controller: l.qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: l10n.requestQty,
                  suffixText: l.item.unit,
                  errorText: qtyError ? l10n.requestQtyInvalid : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (_showRates) ...[
            const SizedBox(width: 12),
            SizedBox(
              width: 150,
              child: TextField(
                key: Key('line.rate.$i'),
                controller: l.rate,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.requestRate, prefixText: '₹ ', suffixText: '/${l.item.unit}'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            ],
          ]),
          if (_showRates && recent != null && recent.recentCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: Row(children: [
                Icon(Icons.history, size: 16, color: Theme.of(context).colorScheme.tertiary),
                const SizedBox(width: 6),
                Expanded(child: Text(recentOrderText(l10n, recent, l.item.unit))),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// "Ordered 2 times here in the last 14 days · last ₹420/bag from Shree Traders".
String recentOrderText(AppLocalizations l10n, RecentOrder r, String unit) {
  final b = StringBuffer(l10n.requestRecentCount(r.recentCount));
  if (r.lastRatePaise != null) {
    b.write(' · ${l10n.requestRecentLast(formatInr(r.lastRatePaise!), unit)}');
    if (r.lastVendor != null) b.write(' ${l10n.requestRecentFrom(r.lastVendor!)}');
  }
  return b.toString();
}
