import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../core/money/quantity.dart';
import '../../../core/widgets/date_field.dart';
import '../../../l10n/app_localizations.dart';
import '../../projects/models/activity.dart' show dateOnly;
import '../models/boq.dart';
import '../state/boq_providers.dart';

String boqQty(double q) => formatQty(q, '').trim();

/// Quantity, date (no future) and note; pops (date, qty, note).
class MeasureSheet extends StatefulWidget {
  const MeasureSheet({super.key, required this.line});

  final BoqLine line;

  @override
  State<MeasureSheet> createState() => _MeasureSheetState();
}

class _MeasureSheetState extends State<MeasureSheet> {
  final _qty = TextEditingController();
  final _note = TextEditingController();
  DateTime? _date = dateOnly(DateTime.now());

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final q = parseQty(_qty.text);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.boqMeasureTitle(widget.line.label), style: Theme.of(context).textTheme.titleLarge),
        Text(l10n.boqMeasured(boqQty(widget.line.measuredQty), boqQty(widget.line.contractQty), widget.line.unit)),
        TextField(
          key: const Key('measure.qty'),
          controller: _qty,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.boqQty, suffixText: widget.line.unit),
          onChanged: (_) => setState(() {}),
        ),
        DateField(
          key: const Key('measure.date'),
          label: l10n.boqMeasuredOn,
          value: _date,
          lastDate: dateOnly(DateTime.now()),
          onChanged: (d) => setState(() => _date = d),
        ),
        TextField(key: const Key('measure.note'), controller: _note, decoration: InputDecoration(labelText: l10n.boqNote)),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('measure.save'),
          onPressed: q == null || q <= 0 || _date == null
              ? null
              : () => Navigator.pop(context, (_date!, q.toDouble(), _note.text.trim().isEmpty ? null : _note.text.trim())),
          child: Text(l10n.actionSave),
        ),
      ]),
    );
  }
}

/// Title, quantity change (±) and amount; pops the record_change_order payload.
class ChangeOrderDialog extends StatefulWidget {
  const ChangeOrderDialog({super.key, required this.line});

  final BoqLine line;

  @override
  State<ChangeOrderDialog> createState() => _ChangeOrderDialogState();
}

class _ChangeOrderDialogState extends State<ChangeOrderDialog> {
  final _title = TextEditingController();
  final _qty = TextEditingController();
  final _amount = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _qty.dispose();
    _amount.dispose();
    super.dispose();
  }

  num? get _q {
    final t = _qty.text.trim();
    final neg = t.startsWith('-') || t.startsWith('−');
    final v = parseQty(t.replaceFirst(RegExp(r'^[-−]'), ''));
    return v == null ? null : (neg ? -v : v);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rate = widget.line.ratePaise;
    final q = _q;
    final amount = _amount.text.trim().isEmpty ? null : rupeesToPaise(_amount.text.replaceFirst(RegExp(r'^[-−]'), ''));
    return AlertDialog(
      title: Text(l10n.boqChangeOrder),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(widget.line.label),
        TextField(key: const Key('change.title'), controller: _title, decoration: InputDecoration(labelText: l10n.boqChangeTitle)),
        TextField(
          key: const Key('change.qty'),
          controller: _qty,
          keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
          decoration: InputDecoration(labelText: l10n.boqChangeQty, suffixText: widget.line.unit),
          onChanged: (_) => setState(() {}),
        ),
        if (rate != null)
          TextField(
            key: const Key('change.amount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l10n.boqChangeAmount,
              prefixText: '₹ ',
              helperText: q == null ? null : l10n.boqChangeDefault(formatInr((q * rate).round().abs())),
            ),
            onChanged: (_) => setState(() {}),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('change.confirm'),
          onPressed: q == null || q == 0
              ? null
              : () => Navigator.pop(context, {
                    if (_title.text.trim().isNotEmpty) 'title': _title.text.trim(),
                    'qty_change': q,
                    if (amount != null) 'amount_paise': q < 0 ? -amount : amount,
                  }),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

/// Billable lines with a quantity each (default all, max billable) and a GST rate; pops the running-bill payload.
class RunningBillSheet extends StatefulWidget {
  const RunningBillSheet({super.key, required this.lines});

  final List<BoqLine> lines;

  @override
  State<RunningBillSheet> createState() => _RunningBillSheetState();
}

class _RunningBillSheetState extends State<RunningBillSheet> {
  late final _qty = {for (final l in widget.lines) l.id: TextEditingController(text: boqQty(l.billableQty).replaceAll(',', ''))};
  final _gst = TextEditingController(text: '18');

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    _gst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final gst = num.tryParse(_gst.text.trim());
    final picked = <Map<String, dynamic>>[];
    var ok = gst != null && gst >= 0;
    for (final l in widget.lines) {
      final t = _qty[l.id]!.text.trim();
      if (t.isEmpty) continue;
      final q = parseQty(t);
      if (q == null || q < 0 || q > l.billableQty + 1e-9) {
        ok = false;
      } else if (q > 0) {
        picked.add({'boq_line_id': l.id, 'qty': q, 'gst_rate': gst});
      }
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.boqRunningBill, style: Theme.of(context).textTheme.titleLarge),
          Text(l10n.boqRunningBillHelp),
          for (final l in widget.lines)
            Row(children: [
              Expanded(child: Text('${l.label} · ${l10n.boqBillable(boqQty(l.billableQty), l.unit)}')),
              SizedBox(
                width: 110,
                child: TextField(
                  key: Key('bill.qty.${l.id}'),
                  controller: _qty[l.id],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(suffixText: l.unit),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
          TextField(
            key: const Key('bill.gst'),
            controller: _gst,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.boqGstRate, suffixText: '%'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('bill.create'),
            onPressed: !ok || picked.isEmpty ? null : () => Navigator.pop(context, {'lines': picked}),
            child: Text(l10n.boqCreateBill),
          ),
        ]),
      ),
    );
  }
}

/// A line's Measurement Book entries, newest first, with delete.
class MbHistorySheet extends ConsumerWidget {
  const MbHistorySheet({super.key, required this.line, required this.onDelete});

  final BoqLine line;
  final void Function(MbEntry e) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final rows = ref.watch(mbEntriesProvider(line.id)).value ?? const <MbEntry>[];
    final day = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    return SafeArea(
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
        Text(l10n.boqMbHistory(line.label), style: Theme.of(context).textTheme.titleLarge),
        if (rows.isEmpty) Text(l10n.boqMbNone),
        for (final e in rows)
          ListTile(
            dense: true,
            title: Text('${boqQty(e.qty)} ${line.unit} · ${day.format(e.measuredOn)}'),
            subtitle: Text([if (e.byName != null) e.byName!, if (e.note != null) e.note!].join(' · ')),
            trailing: IconButton(
              key: Key('mb.delete.${e.id}'),
              tooltip: l10n.actionDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => onDelete(e),
            ),
          ),
      ]),
    );
  }
}
