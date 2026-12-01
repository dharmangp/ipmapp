import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/models/app_role.dart';
import '../../firm/state/session_controller.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../data/labour_repository.dart';
import '../models/labour.dart';
import '../state/labour_providers.dart';
import 'labour_labels.dart';

/// Labour payments: contractor requests to approve, payments to mark paid and to confirm, chowk labour.
class PaymentsTab extends ConsumerStatefulWidget {
  const PaymentsTab({super.key});

  @override
  ConsumerState<PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends ConsumerState<PaymentsTab> {
  String _filter = 'all';

  Future<void> _act(Future<void> Function() action) =>
      runMaterialsAction(context, action, after: () => refreshLabour(ref));

  Future<void> _reject(Payment p) async {
    final l10n = AppLocalizations.of(context);
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.requestReject),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: l10n.requestRejectReason)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(l10n.requestReject)),
        ],
      ),
    );
    if (reason == null || reason.isEmpty || !mounted) return;
    await _act(() => ref.read(labourRepositoryProvider).decideContractorRequest(p.id, false, reason));
  }

  Future<void> _void(Payment p) async {
    final l10n = AppLocalizations.of(context);
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.payVoidTitle),
        content: TextField(key: const Key('void.reason'), controller: c, autofocus: true,
            decoration: InputDecoration(labelText: l10n.stockReason)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.actionCancel)),
          FilledButton(key: const Key('void.confirm'), onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(l10n.payVoid)),
        ],
      ),
    );
    if (reason == null || reason.isEmpty || !mounted) return;
    await _act(() => ref.read(labourRepositoryProvider).rejectPayment(p.id, reason));
  }

  Future<void> _markPaid(Payment p) async {
    final l10n = AppLocalizations.of(context);
    var mode = PayMode.upi;
    final refCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l10n.payMarkPaid),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 8, children: [
              for (final m in PayMode.values)
                ChoiceChip(label: Text(payModeLabel(l10n, m)), selected: mode == m, onSelected: (_) => setState(() => mode = m)),
            ]),
            TextField(controller: refCtl, decoration: InputDecoration(labelText: l10n.payReference)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('markPaid.save'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.actionSave)),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _act(() => ref.read(labourRepositoryProvider).markPaymentPaid(p.id, DateTime.now(), mode, refCtl.text.trim()));
  }

  Future<void> _chowk(String firmId) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _ChowkDialog(firmId: firmId));
    if (ok == true) refreshLabour(ref);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final canPay = ref.watch(myPermissionProvider('payroll.manage')).value ?? false;
    final canApprove = (ref.watch(myPermissionProvider('approvals.approve')).value ?? false) || canPay;
    final canChowk = (ref.watch(myPermissionProvider('labour.manage')).value ?? false) ||
        (ref.watch(myPermissionProvider('attendance.mark')).value ?? false);
    final isAdmin = ref.watch(sessionControllerProvider).activeFirm?.roles.contains(AppRole.admin) ?? false;
    final date = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    final filters = {
      'all': l10n.requestFilterAll,
      'to_approve': l10n.requestFilterToApprove,
      'to_pay': l10n.payFilterToPay,
      'to_confirm': l10n.payFilterToConfirm,
    };

    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final f in filters.entries)
          ChoiceChip(
            key: Key('pay.filter.${f.key}'),
            label: Text(f.value),
            selected: _filter == f.key,
            onSelected: (_) => setState(() => _filter = f.key),
          ),
        if (canChowk)
          OutlinedButton.icon(
            key: const Key('payments.chowk'),
            onPressed: () => _chowk(firmId),
            icon: const Icon(Icons.groups_outlined),
            label: Text(l10n.chowkAdd),
          ),
      ]),
      const SizedBox(height: 8),
      asyncBody(context, ref.watch(paymentsProvider((firmId, _filter))), (rows) {
        if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.payEmpty));
        return Column(children: [
          for (final p in rows)
            Card(
              child: ListTile(
                title: Text('${p.partyName ?? ''} · ${formatInr(p.amountPaise)}'),
                subtitle: Text([
                  paymentStatusLabel(l10n, p.status),
                  if (p.projectName != null) p.projectName!,
                  if (p.stage != null) p.stage == RequestStage.finalBill ? l10n.payStageFinal : l10n.payStageRunning,
                  if (p.mode != null) payModeLabel(l10n, p.mode!),
                  date.format(p.paidOn ?? p.createdAt),
                  if (p.note != null) p.note!,
                ].join(' · ')),
                trailing: Wrap(spacing: 4, children: [
                  if (p.status == PaymentStatus.requested && canApprove) ...[
                    TextButton(
                      key: Key('payment.approve.${p.id}'),
                      onPressed: () => _act(() => ref.read(labourRepositoryProvider).decideContractorRequest(p.id, true, null)),
                      child: Text(l10n.requestApprove),
                    ),
                    TextButton(key: Key('payment.reject.${p.id}'), onPressed: () => _reject(p), child: Text(l10n.requestReject)),
                  ],
                  if (p.status == PaymentStatus.pending && canPay)
                    TextButton(key: Key('payment.markPaid.${p.id}'), onPressed: () => _markPaid(p), child: Text(l10n.payMarkPaid)),
                  if ((p.status == PaymentStatus.pending || p.status == PaymentStatus.pendingVerification) &&
                      canPay &&
                      (!p.markedByMe || isAdmin))
                    TextButton(key: Key('payment.void.${p.id}'), onPressed: () => _void(p), child: Text(l10n.payVoid)),
                  if (p.status == PaymentStatus.pendingVerification && canPay && (!p.markedByMe || isAdmin))
                    TextButton(
                      key: Key('payment.confirm.${p.id}'),
                      onPressed: () => _act(() => ref.read(labourRepositoryProvider).confirmPayment(p.id)),
                      child: Text(l10n.payConfirm),
                    ),
                ]),
              ),
            ),
        ]);
      }, onRetry: () => refreshLabour(ref)),
    ]);
  }
}

class _ChowkDialog extends ConsumerStatefulWidget {
  const _ChowkDialog({required this.firmId});

  final String firmId;

  @override
  ConsumerState<_ChowkDialog> createState() => _ChowkDialogState();
}

class _ChowkDialogState extends ConsumerState<_ChowkDialog> {
  String? _projectId;
  final _trade = TextEditingController();
  final _count = TextEditingController();
  final _rate = TextEditingController();
  final _days = TextEditingController(text: '1');

  int? get _countV => int.tryParse(_count.text.trim());
  int? get _rateV => rupeesToPaise(_rate.text);
  double? get _daysV => double.tryParse(_days.text.trim());

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final projects = [for (final p in ref.watch(projectsListProvider(widget.firmId)).value ?? const []) if (p.status.usesSlot) p];
    _projectId ??= projects.firstOrNull?.id;
    final ok = _projectId != null && _trade.text.trim().isNotEmpty && (_countV ?? 0) > 0 && _rateV != null && (_daysV ?? 0) > 0;
    final amount = ok ? (_countV! * _rateV! * _daysV!).round() : null;
    Widget field(TextEditingController c, String key, String label, {bool number = true}) => TextField(
          key: Key(key),
          controller: c,
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => setState(() {}),
        );
    return AlertDialog(
      title: Text(l10n.chowkAdd),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(
            key: const Key('chowk.project'),
            isExpanded: true,
            initialValue: _projectId,
            decoration: InputDecoration(labelText: l10n.punchProject),
            items: [for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name))],
            onChanged: (v) => setState(() => _projectId = v),
          ),
          field(_trade, 'chowk.trade', l10n.planChowkTrade, number: false),
          field(_count, 'chowk.count', l10n.planChowkCount),
          field(_rate, 'chowk.rate', l10n.chowkRate),
          field(_days, 'chowk.days', l10n.chowkDays),
          const SizedBox(height: 8),
          if (amount != null) Text(formatInr(amount), key: const Key('chowk.amount'), style: Theme.of(context).textTheme.titleLarge),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('chowk.save'),
          onPressed: ok
              ? () async {
                  final navigator = Navigator.of(context);
                  final id = await runMaterialsAction(
                      context,
                      () => ref.read(labourRepositoryProvider).addChowkEntry(
                          _projectId!, DateUtils.dateOnly(DateTime.now()), _trade.text.trim(), _countV!, _rateV!, _daysV!));
                  if (id != null) navigator.pop(true);
                }
              : null,
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}
