import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../data/accounts_repository.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'bill_sheet.dart' show rupeesText;
import 'money_labels.dart';

/// Records money received from the client, allocated against the project's unpaid tax invoices.
class ReceiptSheet extends ConsumerStatefulWidget {
  const ReceiptSheet({super.key, required this.projectId, this.invoiceId});

  final String projectId;

  /// Pre-fills the allocation for this invoice.
  final String? invoiceId;

  @override
  ConsumerState<ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends ConsumerState<ReceiptSheet> {
  final _id = const Uuid().v4();
  final _amount = TextEditingController();
  final _ref = TextEditingController();
  final _alloc = <String, TextEditingController>{};
  PayMode _mode = PayMode.bank;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  bool _saving = false;

  TextEditingController _ctl(InvoiceRow i) => _alloc.putIfAbsent(
      i.id, () => TextEditingController(text: i.id == widget.invoiceId ? rupeesText(i.balancePaise) : ''));

  Map<String, int>? _allocations(List<InvoiceRow> invoices) {
    final out = <String, int>{};
    for (final i in invoices) {
      final text = _ctl(i).text.trim();
      if (text.isEmpty) continue;
      final v = rupeesToPaise(text);
      if (v == null || v > i.balancePaise) return null;
      if (v > 0) out[i.id] = v;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final invoices = [
      for (final i in ref.watch(invoicesProvider((firmId, widget.projectId, 'unpaid'))).value ?? const <InvoiceRow>[])
        if (i.kind == InvoiceKind.taxInvoice && i.balancePaise > 0) i,
    ];
    if (widget.invoiceId != null && _amount.text.isEmpty) {
      final i = invoices.where((i) => i.id == widget.invoiceId).firstOrNull;
      if (i != null) _amount.text = rupeesText(i.balancePaise);
    }
    final amount = rupeesToPaise(_amount.text);
    final alloc = _allocations(invoices);
    final allocated = alloc?.values.fold(0, (s, v) => s + v) ?? 0;
    final ok = !_saving && amount != null && amount > 0 && alloc != null && allocated <= amount;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.receiptTitle, style: Theme.of(context).textTheme.titleLarge),
          TextField(
            key: const Key('receipt.amount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.receiptAmount),
            onChanged: (_) => setState(() {}),
          ),
          Wrap(spacing: 8, children: [
            for (final m in PayMode.values)
              ChoiceChip(label: Text(payModeLabel(l10n, m)), selected: _mode == m, onSelected: (_) => setState(() => _mode = m)),
          ]),
          TextField(controller: _ref, decoration: InputDecoration(labelText: l10n.payReference)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.event_outlined),
              label: Text('${l10n.receiptDate}: ${shortDate(context, _date)}'),
              onPressed: () async {
                final d = await pickDate(context, _date, last: DateUtils.dateOnly(DateTime.now()));
                if (d != null) setState(() => _date = d);
              },
            ),
          ),
          if (invoices.isNotEmpty) Text(l10n.receiptAgainst, style: Theme.of(context).textTheme.labelLarge),
          for (final i in invoices)
            TextField(
              key: Key('receipt.alloc.${i.id}'),
              controller: _ctl(i),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: '${i.number ?? ''} · ${l10n.invBalance(formatInr(i.balancePaise))}'),
              onChanged: (_) => setState(() {}),
            ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('receipt.save'),
            onPressed: ok
                ? () async {
                    setState(() => _saving = true);
                    final navigator = Navigator.of(context);
                    final id = await runMaterialsAction(
                        context,
                        () => ref.read(accountsRepositoryProvider).recordReceipt({
                              'id': _id,
                              'project_id': widget.projectId,
                              'received_on': dbDay(_date),
                              'amount_paise': amount,
                              'mode': _mode.db,
                              'reference': _ref.text.trim().isEmpty ? null : _ref.text.trim(),
                              'allocations': alloc,
                            }));
                    if (!mounted) return;
                    setState(() => _saving = false);
                    if (id != null) {
                      refreshMoney(ref);
                      if (navigator.canPop()) navigator.pop(true);
                    }
                  }
                : null,
            child: Text(l10n.actionSave),
          ),
        ]),
      ),
    );
  }
}
