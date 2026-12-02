import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../ai/data/ai_repository.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/state/projects_providers.dart';
import '../data/accounts_repository.dart';
import '../logic/gst.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'money_labels.dart';

String rupeesText(int paise) => paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

class _Line {
  _Line({this.poLineId, this.poRate, String desc = '', double qty = 1, int? rate})
      : desc = TextEditingController(text: desc),
        qty = TextEditingController(text: qty == qty.roundToDouble() ? qty.toStringAsFixed(0) : '$qty'),
        rate = TextEditingController(text: rate == null ? '' : rupeesText(rate));

  final String? poLineId;
  final int? poRate;
  final TextEditingController desc;
  final TextEditingController qty;
  final TextEditingController rate;
  double gst = 18;

  double? get qtyV => double.tryParse(qty.text.trim());
  int? get rateV => rupeesToPaise(rate.text);
  bool get differs => poRate != null && rateV != null && rateV != poRate;
  bool get ok => desc.text.trim().isNotEmpty && (qtyV ?? 0) > 0 && rateV != null;
}

/// Records a vendor bill, from a PO (lines prefilled with the PO rates) or on its own (services, transport).
class BillSheet extends ConsumerStatefulWidget {
  const BillSheet({super.key, required this.firmId, this.poId});

  final String firmId;
  final String? poId;

  @override
  ConsumerState<BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends ConsumerState<BillSheet> {
  final _id = const Uuid().v4();
  final _no = TextEditingController();
  final _lines = <_Line>[];
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  bool _gst = true;
  String? _vendorId;
  String? _projectId;
  String? _headId;
  bool _prefilled = false;
  final _photos = <PickedFile>[];
  bool _saving = false;
  String? _aiHint;
  bool _reading = false;
  int _epoch = 0; // bumped when a read bill refills the form, so dropdowns show the new values

  bool get _ok =>
      !_saving && !_reading && _vendorId != null && _headId != null && _no.text.trim().isNotEmpty && _lines.isNotEmpty && _lines.every((l) => l.ok);

  int get _total {
    var t = 0;
    for (final l in _lines.where((l) => l.ok)) {
      final taxable = lineTaxable(l.qtyV!, l.rateV!);
      t += taxable + (_gst ? ((taxable * l.gst / 100)).round() : 0);
    }
    return t;
  }

  void _prefill(PurchaseOrder po, List<CostHead> heads) {
    if (_prefilled) return;
    _prefilled = true;
    _vendorId = po.vendorId;
    _projectId = po.projectId;
    _headId ??= heads.where((h) => h.systemKey == 'material').firstOrNull?.id;
    for (final l in po.lines) {
      if (l.receivedQty != null && l.receivedQty! <= 0) continue;
      _lines.add(_Line(poLineId: l.id, poRate: l.ratePaise, desc: l.itemName, qty: l.receivedQty ?? l.qty, rate: l.ratePaise));
    }
  }

  /// Reads a bill photo or PDF with AI and fills the form; nothing is saved until Save. An unmatched vendor is left
  /// for the person to pick, with what the bill says shown as a hint.
  Future<void> _readBill({required bool pdf}) async {
    final l10n = AppLocalizations.of(context);
    final pickers = ref.read(pickersProvider);
    final file = pdf ? await pickers.document() : (await pickers.photos(max: 1)).firstOrNull;
    if (file == null || !mounted) return;
    final mime = file.mime ?? '';
    if (mime != 'application/pdf' && !mime.startsWith('image/')) return;
    setState(() => _reading = true);
    final draft = await runMaterialsAction(
        context,
        () => ref.read(aiRepositoryProvider).draft('bill', widget.firmId, {
              'file': {'mime': mime, 'base64': base64Encode(file.bytes)},
            }));
    if (!mounted) return;
    setState(() => _reading = false);
    if (draft == null) return;
    final lines = [for (final l in (draft['lines'] as List? ?? const [])) Map<String, dynamic>.from(l as Map)];
    final date = DateTime.tryParse(draft['bill_date'] as String? ?? '');
    setState(() {
      if (mime.startsWith('image/')) _photos.add(file);
      _no.text = draft['bill_no'] as String? ?? _no.text;
      if (date != null && !date.isAfter(DateTime.now())) _date = DateUtils.dateOnly(date);
      _vendorId = draft['vendor_id'] as String?;
      _aiHint = _vendorId == null ? l10n.billAiVendorHint(draft['vendor_name'] as String? ?? '', draft['gstin'] as String? ?? '-') : null;
      if (lines.isNotEmpty) {
        _lines
          ..clear()
          ..addAll([
            for (final l in lines)
              _Line(desc: l['description'] as String? ?? '', qty: (l['qty'] as num? ?? 1).toDouble(), rate: (l['rate_paise'] as num?)?.toInt())
                ..gst = gstRates.contains((l['gst_rate'] as num? ?? 18).toDouble()) ? (l['gst_rate'] as num).toDouble() : 18,
          ]);
        _gst = lines.any((l) => ((l['gst_rate'] as num?) ?? 0) > 0);
      }
      _epoch++;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final repo = ref.read(accountsRepositoryProvider);
    final navigator = Navigator.of(context);
    final id = await runMaterialsAction(context, () async {
      final paths = [for (final (i, p) in _photos.indexed) await repo.uploadBillPhoto(widget.firmId, _id, i, p.bytes)];
      return repo.recordPurchaseBill({
        'id': _id,
        'vendor_id': _vendorId,
        if (widget.poId != null) 'po_id': widget.poId,
        if (widget.poId == null && _projectId != null) 'project_id': _projectId,
        'cost_head_id': _headId,
        'bill_no': _no.text.trim(),
        'bill_date': dbDay(_date),
        'bill_type': _gst ? 'gst' : 'non_gst',
        'photo_paths': paths,
        'lines': [
          for (final l in _lines)
            BillLineInput(poLineId: l.poLineId, description: l.desc.text.trim(), qty: l.qtyV!, ratePaise: l.rateV!, gstRate: _gst ? l.gst : 0)
                .toJson(),
        ],
      });
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (id != null) {
      refreshMoney(ref);
      if (navigator.canPop()) navigator.pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final heads = [for (final h in ref.watch(costHeadsProvider(widget.firmId)).value ?? const <CostHead>[]) if (h.active) h];
    final po = widget.poId == null ? null : ref.watch(purchaseOrderProvider(widget.poId!)).value;
    if (po != null) _prefill(po, heads);
    if (widget.poId == null && _lines.isEmpty) _lines.add(_Line());
    _headId ??= heads.firstOrNull?.id;
    final vendors = ref.watch(vendorsProvider(widget.firmId)).value ?? const <VendorRow>[];
    final projects = [for (final p in ref.watch(projectsListProvider(widget.firmId)).value ?? const []) if (p.status.usesSlot) p];
    final today = DateUtils.dateOnly(DateTime.now());

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(po == null ? l10n.billTitle : '${l10n.billTitle} · ${po.label} · ${po.vendorName}',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (widget.poId == null) ...[
            Wrap(spacing: 8, children: [
              TextButton.icon(
                key: const Key('bill.ai'),
                onPressed: _saving || _reading ? null : () => _readBill(pdf: false),
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(l10n.billAiRead),
              ),
              TextButton.icon(
                key: const Key('bill.aiPdf'),
                onPressed: _saving || _reading ? null : () => _readBill(pdf: true),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(l10n.billAiReadPdf),
              ),
            ]),
            if (_reading) const LinearProgressIndicator(key: Key('bill.ai.reading')),
            KeyedSubtree(
              key: ValueKey('vendor-$_epoch'),
              child: DropdownButtonFormField<String>(
                key: const Key('bill.vendor'),
                isExpanded: true,
                initialValue: _vendorId,
                decoration: InputDecoration(labelText: l10n.billVendor),
                items: [for (final v in vendors) DropdownMenuItem(value: v.id, child: Text(v.name))],
                onChanged: (v) => setState(() {
                  _vendorId = v;
                  _aiHint = null;
                }),
              ),
            ),
            if (_aiHint != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_aiHint!, key: const Key('bill.ai.hint'), style: TextStyle(color: Theme.of(context).colorScheme.tertiary)),
              ),
            DropdownButtonFormField<String?>(
              key: const Key('bill.project'),
              isExpanded: true,
              initialValue: _projectId,
              decoration: InputDecoration(labelText: l10n.expProject),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.billNoProject)),
                for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name)),
              ],
              onChanged: (v) => setState(() => _projectId = v),
            ),
          ],
          DropdownButtonFormField<String>(
            key: const Key('bill.head'),
            isExpanded: true,
            initialValue: _headId,
            decoration: InputDecoration(labelText: l10n.expHead),
            items: [for (final h in heads) DropdownMenuItem(value: h.id, child: Text(h.name))],
            onChanged: (v) => setState(() => _headId = v),
          ),
          TextField(
            key: const Key('bill.no'),
            controller: _no,
            decoration: InputDecoration(labelText: l10n.billNo),
            onChanged: (_) => setState(() {}),
          ),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            TextButton.icon(
              key: const Key('bill.date'),
              icon: const Icon(Icons.event_outlined),
              label: Text('${l10n.billDate}: ${shortDate(context, _date)}'),
              onPressed: () async {
                final d = await pickDate(context, _date, last: today);
                if (d != null) setState(() => _date = d);
              },
            ),
            ChoiceChip(key: const Key('bill.type.gst'), label: Text(l10n.billTypeGst), selected: _gst, onSelected: (_) => setState(() => _gst = true)),
            ChoiceChip(
                key: const Key('bill.type.non_gst'), label: Text(l10n.billTypeNonGst), selected: !_gst, onSelected: (_) => setState(() => _gst = false)),
          ]),
          const SizedBox(height: 8),
          for (final (i, l) in _lines.indexed)
            Padding(
              key: ValueKey('line-$i-$_epoch'),
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  key: Key('bill.desc.$i'),
                  controller: l.desc,
                  decoration: InputDecoration(labelText: l10n.billLineDesc),
                  onChanged: (_) => setState(() {}),
                ),
                Row(children: [
                  Expanded(
                    child: TextField(
                      key: Key('bill.qty.$i'),
                      controller: l.qty,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.billLineQty),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: Key('bill.rate.$i'),
                      controller: l.rate,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.billLineRate),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (_gst) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 110,
                      child: DropdownButtonFormField<double>(
                        key: Key('bill.gst.$i'),
                        isExpanded: true,
                        initialValue: l.gst,
                        decoration: InputDecoration(labelText: l10n.billLineGst),
                        items: [for (final r in gstRates) DropdownMenuItem(value: r, child: Text('${r == r.roundToDouble() ? r.toInt() : r}'))],
                        onChanged: (v) => setState(() => l.gst = v ?? 18),
                      ),
                    ),
                  ],
                ]),
                if (l.differs)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(l10n.billRateDiffers, style: TextStyle(color: Colors.amber.shade800)),
                  ),
              ]),
            ),
          if (widget.poId == null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('bill.addLine'),
                onPressed: () => setState(() => _lines.add(_Line())),
                icon: const Icon(Icons.add),
                label: Text(l10n.billAddLine),
              ),
            ),
          Row(children: [
            OutlinedButton.icon(
              key: const Key('bill.photos'),
              onPressed: () async {
                final picked = await ref.read(pickersProvider).photos(max: 3);
                if (mounted) setState(() => _photos.addAll(picked));
              },
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(l10n.billPhotos),
            ),
            const SizedBox(width: 12),
            if (_photos.isNotEmpty) Text(l10n.expPhotoCount(_photos.length)),
            const Spacer(),
            Text(l10n.billTotal(formatInr(_total)), style: Theme.of(context).textTheme.titleMedium),
          ]),
          const SizedBox(height: 12),
          FilledButton(key: const Key('bill.save'), onPressed: _ok ? _save : null, child: Text(l10n.actionSave)),
        ]),
      ),
    );
  }
}
