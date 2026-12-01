import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../../firm/state/session_controller.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../team/state/team_providers.dart';
import '../data/accounts_repository.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'bill_sheet.dart';
import 'money_labels.dart';

/// Purchases: the payment queue, GST bills missing, orders (to bill) and vendor payments.
class PurchasesTab extends ConsumerStatefulWidget {
  const PurchasesTab({super.key});

  @override
  ConsumerState<PurchasesTab> createState() => _PurchasesTabState();
}

class _PurchasesTabState extends ConsumerState<PurchasesTab> {
  String _orders = 'unbilled';

  Future<void> _act(Future<void> Function() action) => runMaterialsAction(context, action, after: () => refreshMoney(ref));

  Future<void> _bill(String firmId, {String? poId}) => showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => BillSheet(firmId: firmId, poId: poId),
      );

  Future<void> _pay(List<QueueRow> queue, QueueRow row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _PayDialog(vendorId: row.vendorId, vendorName: row.vendorName, bills: [
        for (final q in queue)
          if (q.vendorId == row.vendorId) q,
      ]),
    );
    if (ok == true) refreshMoney(ref);
  }

  Future<void> _markPaid(VendorPayment p) async {
    final l10n = AppLocalizations.of(context);
    var mode = PayMode.bank;
    var date = DateUtils.dateOnly(DateTime.now());
    final refCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l10n.payMarkPaid),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, children: [
              for (final m in PayMode.values)
                ChoiceChip(label: Text(payModeLabel(l10n, m)), selected: mode == m, onSelected: (_) => setState(() => mode = m)),
            ]),
            TextField(controller: refCtl, decoration: InputDecoration(labelText: l10n.payReference)),
            TextButton.icon(
              key: const Key('markPaid.date'),
              icon: const Icon(Icons.event_outlined),
              label: Text('${l10n.payPaidOn}: ${shortDate(ctx, date)}'),
              onPressed: () async {
                final d = await pickDate(ctx, date, last: DateUtils.dateOnly(DateTime.now()));
                if (d != null) setState(() => date = d);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('markPaid.save'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.actionSave)),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _act(() => ref.read(accountsRepositoryProvider).markPaymentPaid(p.id, date, mode, refCtl.text.trim()));
  }

  Future<void> _apply(String firmId, VendorPayment p) async {
    final l10n = AppLocalizations.of(context);
    final queue = await ref.read(billQueueProvider(firmId).future);
    if (!mounted) return;
    final map = await showApplyDialog(context, title: l10n.applyAdvance, availablePaise: p.unallocatedPaise, rows: [
      for (final q in queue)
        if (q.vendorId == p.vendorId) (id: q.billId, label: q.billNo, maxPaise: q.outstandingPaise),
    ]);
    if (map == null || !mounted) return;
    await _act(() => ref.read(accountsRepositoryProvider).allocateVendorAdvance(p.id, map));
  }

  Future<void> _void(VendorPayment p) async {
    final l10n = AppLocalizations.of(context);
    final reason = await askReason(context, title: l10n.payVoidTitle, confirm: l10n.payVoid);
    if (reason == null || !mounted) return;
    await _act(() => ref.read(accountsRepositoryProvider).rejectPayment(p.id, reason));
  }

  Widget _section(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    bool can(String key) => ref.watch(myPermissionProvider(key)).value ?? false;
    final canPay = can('accounts.manage');
    final canSee = canPay || can('money.view');
    final canBill = canPay || can('materials.buy');
    final isAdmin = ref.watch(sessionControllerProvider).activeFirm?.roles.contains(AppRole.admin) ?? false;

    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 96), children: [
      if (canBill)
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            key: const Key('purchases.addBill'),
            onPressed: () => _bill(firmId),
            icon: const Icon(Icons.add),
            label: Text(l10n.purAddBill),
          ),
        ),
      if (canSee) ...[
        _section(context, l10n.purSectionQueue),
        asyncBody(context, ref.watch(billQueueProvider(firmId)), (queue) {
          if (queue.isEmpty) return Padding(padding: const EdgeInsets.all(8), child: Text(l10n.purNothingToPay));
          return Column(children: [
            for (final q in queue)
              Card(
                child: ListTile(
                  title: Text('${q.vendorName} · ${q.billNo} · ${formatInr(q.outstandingPaise)}'),
                  subtitle: Text(
                    [l10n.purDue(shortDate(context, q.dueDate)), if (q.projectName != null) q.projectName!].join(' · '),
                  ),
                  trailing: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (q.daysOverdue > 0) flagChip(context, l10n.purOverdue(q.daysOverdue)),
                    if (canPay) TextButton(key: Key('queue.pay.${q.billId}'), onPressed: () => _pay(queue, q), child: Text(l10n.purPay)),
                  ]),
                ),
              ),
          ]);
        }),
      ],
      _section(context, l10n.purSectionMissing),
      asyncBody(context, ref.watch(missingGstBillsProvider(firmId)), (rows) {
        if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(8), child: Text(l10n.purNothing));
        return Column(children: [
          for (final m in rows)
            Card(
              child: ListTile(
                leading: Icon(Icons.warning_amber_outlined, color: Theme.of(context).colorScheme.error),
                title: Text('PO-${m.poNumber.toString().padLeft(4, '0')} · ${m.vendorName}'),
                subtitle: m.deliveredAt == null ? null : Text(l10n.purDeliveredOn(shortDate(context, m.deliveredAt!))),
                trailing: canBill
                    ? TextButton(key: Key('missing.bill.${m.poId}'), onPressed: () => _bill(firmId, poId: m.poId), child: Text(l10n.purRecordBill))
                    : null,
              ),
            ),
        ]);
      }),
      _section(context, l10n.purSectionOrders),
      Wrap(spacing: 8, children: [
        for (final f in {'unbilled': l10n.purFilterUnbilled, 'all': l10n.purFilterAll}.entries)
          ChoiceChip(
            key: Key('po.filter.${f.key}'),
            label: Text(f.value),
            selected: _orders == f.key,
            onSelected: (_) => setState(() => _orders = f.key),
          ),
      ]),
      asyncBody(context, ref.watch(purchaseOrdersProvider((firmId, _orders))), (rows) {
        if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(8), child: Text(l10n.purNothing));
        return Column(children: [
          for (final o in rows)
            Card(
              child: ListTile(
                title: Text('${o.label} · ${o.vendorName} · ${formatInr(o.totalPaise)}'),
                subtitle: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text([o.locationName ?? '', if (o.grnLabel != null) o.grnLabel!, if (o.billed) l10n.purBilled].join(' · ')),
                  if (o.hasVariance) flagChip(context, l10n.purVariance),
                ]),
                trailing: canBill && !o.billed && o.status == PoStatus.received
                    ? TextButton(key: Key('po.bill.${o.id}'), onPressed: () => _bill(firmId, poId: o.id), child: Text(l10n.purRecordBill))
                    : null,
              ),
            ),
        ]);
      }),
      if (canSee) ...[
        _section(context, l10n.purSectionPayments),
        asyncBody(context, ref.watch(vendorPaymentsProvider((firmId, 'all'))), (rows) {
          if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(8), child: Text(l10n.purNothing));
          return Column(children: [
            for (final p in rows)
              Card(
                child: ListTile(
                  title: Text('${p.vendorName} · ${formatInr(p.amountPaise)}'),
                  subtitle: Text([
                    paymentStatusLabel(l10n, p.status),
                    for (final a in p.allocations) a.billNo,
                    if (p.mode != null) payModeLabel(l10n, p.mode!),
                    if (p.paidOn != null) shortDate(context, p.paidOn!),
                    if (p.note != null) p.note!,
                  ].join(' · ')),
                  trailing: canPay
                      ? Wrap(spacing: 4, children: [
                          if (p.status != PaymentStatus.rejected && p.unallocatedPaise > 0)
                            TextButton(key: Key('vpay.apply.${p.id}'), onPressed: () => _apply(firmId, p), child: Text(l10n.applyAdvance)),
                          if (p.status == PaymentStatus.pending)
                            TextButton(key: Key('vpay.markPaid.${p.id}'), onPressed: () => _markPaid(p), child: Text(l10n.payMarkPaid)),
                          if ((p.status == PaymentStatus.pending || p.status == PaymentStatus.pendingVerification) &&
                              (!p.markedByMe || isAdmin))
                            TextButton(key: Key('vpay.void.${p.id}'), onPressed: () => _void(p), child: Text(l10n.payVoid)),
                          if (p.status == PaymentStatus.pendingVerification && (!p.markedByMe || isAdmin))
                            TextButton(
                              key: Key('vpay.confirm.${p.id}'),
                              onPressed: () => _act(() => ref.read(accountsRepositoryProvider).confirmPayment(p.id)),
                              child: Text(l10n.payConfirm),
                            ),
                        ])
                      : null,
                ),
              ),
          ]);
        }),
      ],
    ]);
  }
}

/// Pays a vendor: an amount, allocated against their open bills; the rest is an advance.
class _PayDialog extends ConsumerStatefulWidget {
  const _PayDialog({required this.vendorId, required this.vendorName, required this.bills});

  final String vendorId;
  final String vendorName;
  final List<QueueRow> bills;

  @override
  ConsumerState<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends ConsumerState<_PayDialog> {
  late final _amount = TextEditingController(text: rupeesText(widget.bills.fold(0, (s, b) => s + b.outstandingPaise)));
  late final _alloc = {for (final b in widget.bills) b.billId: TextEditingController(text: rupeesText(b.outstandingPaise))};
  final _note = TextEditingController();
  bool _saving = false;

  Map<String, int>? get _allocations {
    final out = <String, int>{};
    for (final b in widget.bills) {
      final text = _alloc[b.billId]!.text.trim();
      if (text.isEmpty) continue;
      final v = rupeesToPaise(text);
      if (v == null || v > b.outstandingPaise) return null;
      if (v > 0) out[b.billId] = v;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final amount = rupeesToPaise(_amount.text);
    final alloc = _allocations;
    final allocated = alloc?.values.fold(0, (s, v) => s + v) ?? 0;
    final ok = !_saving && amount != null && amount > 0 && alloc != null && allocated <= amount;
    return AlertDialog(
      title: Text('${l10n.payVendorTitle} · ${widget.vendorName}'),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            key: const Key('pay.amount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.payAmountLabel),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(l10n.payAgainstBills, style: Theme.of(context).textTheme.labelLarge),
          for (final b in widget.bills)
            TextField(
              key: Key('pay.alloc.${b.billId}'),
              controller: _alloc[b.billId],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: '${b.billNo} · ${formatInr(b.outstandingPaise)}'),
              onChanged: (_) => setState(() {}),
            ),
          TextField(controller: _note, decoration: InputDecoration(labelText: l10n.payNoteLabel)),
          if (ok && amount > allocated)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(l10n.payAdvanceRest(formatInr(amount - allocated)))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('pay.save'),
          onPressed: ok
              ? () async {
                  setState(() => _saving = true);
                  final navigator = Navigator.of(context);
                  final id = await runMaterialsAction(
                      context,
                      () => ref.read(accountsRepositoryProvider).createVendorPayment(
                          widget.vendorId, amount, alloc, null, _note.text.trim().isEmpty ? null : _note.text.trim()));
                  if (!mounted) return;
                  setState(() => _saving = false);
                  if (id != null) navigator.pop(true);
                }
              : null,
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}
