import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/money/money.dart';
import '../../../core/money/quantity.dart';
import '../../../l10n/app_localizations.dart';
import '../../projects/logic/pickers.dart';
import '../../team/state/team_providers.dart';
import '../data/materials_repository.dart';
import '../models/catalog.dart';
import '../models/request.dart';
import '../state/materials_providers.dart';
import 'materials_helpers.dart';
import 'materials_labels.dart';

/// One request: header, status steps, lines, files and the actions the caller may take now.
class RequestDetailPage extends ConsumerWidget {
  const RequestDetailPage({super.key, required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final request = ref.watch(requestDetailProvider(requestId));
    return Scaffold(
      appBar: AppBar(title: Text(request.value?.displayNumber ?? l10n.requestTitle)),
      body: asyncBody(context, request, (r) => _Body(request: r),
          onRetry: () => ref.invalidate(requestDetailProvider(requestId))),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.request});

  final MaterialRequest request;

  MaterialRequest get r => request;

  Future<void> _act(BuildContext context, WidgetRef ref, Future<void> Function() action, {bool stock = false}) async {
    await runMaterialsAction(context, action, after: () {
      refreshRequests(ref, r.id);
      if (stock) refreshStock(ref);
    });
  }

  Future<void> _approve(BuildContext context, WidgetRef ref) async {
    final marks = await showModalBottomSheet<Map<String, String>>(
        context: context, isScrollControlled: true, builder: (_) => _ApproveSheet(request: r));
    if (marks == null || !context.mounted) return;
    await _act(context, ref, () => ref.read(materialsRepositoryProvider).approveRequest(r.id, marks));
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final reason = await _textDialog(context, l10n.requestRejectTitle, l10n.requestRejectReason, 'reject');
    if (reason == null || !context.mounted) return;
    await _act(context, ref, () => ref.read(materialsRepositoryProvider).rejectRequest(r.id, reason));
  }

  Future<void> _assign(BuildContext context, WidgetRef ref) async {
    final result = await showModalBottomSheet<(String, Map<String, String>)>(
        context: context, isScrollControlled: true, builder: (_) => _AssignSheet(request: r));
    if (result == null || !context.mounted) return;
    await _act(context, ref, () => ref.read(materialsRepositoryProvider).assignPurchase(r.id, result.$1, result.$2));
  }

  Future<void> _deliver(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final result = await showModalBottomSheet<(Map<String, DeliveryInput>, List<PickedFile>)>(
        context: context, isScrollControlled: true, builder: (_) => _DeliverySheet(request: r));
    if (result == null || !context.mounted) return;
    final repo = ref.read(materialsRepositoryProvider);
    String? balanceId;
    var ok = false;
    await _act(context, ref, () async {
      balanceId = await repo.recordDelivery(r.id, result.$1);
      ok = true;
      for (final p in result.$2) {
        await repo.uploadRequestFile(r.firmId, r.id, p.bytes, p.name, p.mime, RequestFileKind.deliveryPhoto);
      }
    }, stock: true);
    if (!ok || balanceId == null) return;
    try {
      final balance = await repo.getMaterialRequest(balanceId!);
      messenger.showSnackBar(SnackBar(
        content: Text(l10n.requestBalanceSaved(balance.lines.length, balance.displayNumber)),
        action: SnackBarAction(label: l10n.actionOpen, onPressed: () => router.go('/materials/requests/${balance.id}')),
      ));
    } catch (_) {
      // The delivery is saved; the balance shows in the request list.
    }
  }

  Future<void> _bill(BuildContext context, WidgetRef ref) async {
    final result = await showModalBottomSheet<(BillType, PaymentMode, List<PickedFile>)>(
        context: context, isScrollControlled: true, builder: (_) => const _BillSheet());
    if (result == null || !context.mounted) return;
    final repo = ref.read(materialsRepositoryProvider);
    await _act(context, ref, () async {
      await repo.recordBill(r.id, result.$1, result.$2);
      for (final p in result.$3) {
        await repo.uploadRequestFile(r.firmId, r.id, p.bytes, p.name, p.mime, RequestFileKind.bill);
      }
    });
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.requestCancelTitle(r.displayNumber)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionBack)),
          FilledButton(key: const Key('cancel.confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.requestCancel)),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    await _act(context, ref, () => ref.read(materialsRepositoryProvider).cancelRequest(r.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(materialsRepositoryProvider);
    final theme = Theme.of(context);
    final date = DateFormat('d MMM y, h:mm a', Localizations.localeOf(context).toLanguageTag());

    final actions = <Widget>[
      if (r.can.edit)
        OutlinedButton.icon(
          key: const Key('request.edit'),
          onPressed: () => context.go('/materials/requests/${r.id}/edit'),
          icon: const Icon(Icons.edit_outlined),
          label: Text(l10n.requestEdit),
        ),
      if (r.can.submit)
        FilledButton(
            key: const Key('request.submit'),
            onPressed: () => _act(context, ref, () => repo.submitRequest(r.id)),
            child: Text(l10n.requestSubmit)),
      if (r.can.approve) ...[
        FilledButton(key: const Key('request.approve'), onPressed: () => _approve(context, ref), child: Text(l10n.requestApprove)),
        OutlinedButton(key: const Key('request.reject'), onPressed: () => _reject(context, ref), child: Text(l10n.requestReject)),
      ],
      if (r.can.buy)
        FilledButton(key: const Key('request.buy'), onPressed: () => _assign(context, ref), child: Text(l10n.requestAssign)),
      if (r.can.pickup)
        FilledButton(
            key: const Key('request.pickup'),
            onPressed: () => _act(context, ref, () => repo.markPickedUp(r.id)),
            child: Text(l10n.requestPickedUp)),
      if (r.can.deliver)
        FilledButton(key: const Key('request.deliver'), onPressed: () => _deliver(context, ref), child: Text(l10n.requestDeliver)),
      if (r.can.bill)
        FilledButton(key: const Key('request.bill'), onPressed: () => _bill(context, ref), child: Text(l10n.requestBill)),
      if (r.can.verify)
        FilledButton(
            key: const Key('request.verify'),
            onPressed: () => _act(context, ref, () => repo.verifyRequest(r.id)),
            child: Text(l10n.requestVerify)),
      if (r.can.cancel)
        TextButton(key: const Key('request.cancel'), onPressed: () => _cancel(context, ref), child: Text(l10n.requestCancel)),
    ];

    final stepIndex = RequestStatus.flow.indexOf(r.status);
    return RefreshIndicator(
      onRefresh: () async => refreshRequests(ref, r.id),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Chip(label: Text(requestStatusLabel(l10n, r.status))),
          Chip(label: Text(urgencyLabel(l10n, r.urgency))),
          if (r.kind == RequestKind.photo) Chip(avatar: const Icon(Icons.photo_camera_outlined, size: 16), label: Text(l10n.requestPhotoKind)),
        ]),
        const SizedBox(height: 8),
        Text(r.locationName, style: theme.textTheme.titleLarge),
        Text([
          if (r.requestedByName != null) l10n.requestRaisedBy(r.requestedByName!),
          date.format(r.createdAt),
        ].join(' · ')),
        if (r.riderName != null) Text(l10n.requestRider(r.riderName!)),
        if (r.parentNumber != null)
          TextButton(
            onPressed: () => context.go('/materials/requests/${r.parentRequestId}'),
            child: Text(l10n.requestBalanceOf(requestNumber(r.parentNumber!))),
          ),
        if (r.rejectionReason != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l10n.requestRejectedBecause(r.rejectionReason!), style: TextStyle(color: theme.colorScheme.error)),
          ),
        if (r.billType != null)
          Text([billTypeLabel(l10n, r.billType!), if (r.paymentMode != null) paymentModeLabel(l10n, r.paymentMode!)].join(' · ')),
        if (r.remarks != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(r.remarks!)),
        if (stepIndex >= 0) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 4, runSpacing: 4, children: [
            for (var i = 0; i < RequestStatus.flow.length; i++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(i <= stepIndex ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 16, color: i <= stepIndex ? theme.colorScheme.primary : theme.colorScheme.outline),
                const SizedBox(width: 2),
                Text(requestStatusLabel(l10n, RequestStatus.flow[i]), style: theme.textTheme.bodySmall),
                if (i < RequestStatus.flow.length - 1) const Icon(Icons.chevron_right, size: 16),
              ]),
          ]),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
        const SizedBox(height: 16),
        Text(l10n.requestItems, style: theme.textTheme.titleMedium),
        for (final l in r.lines)
          Card(
            child: ListTile(
              title: Text(l.itemName),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.ratePaise == null
                    ? formatQty(l.qty, l.unit)
                    : '${formatQty(l.qty, l.unit)} × ${formatInr(l.ratePaise!)} = ${formatInr(l.totalPaise!)}'),
                if (l.rateStatus == LineRateStatus.wrong)
                  Text(l10n.requestRateWrong, style: TextStyle(color: theme.colorScheme.error)),
                if (l.vendorName != null) Text(l10n.requestVendor(l.vendorName!)),
                if (l.unavailable)
                  Text(l10n.requestUnavailable)
                else if (l.deliveredQty != null)
                  Text(l10n.requestDelivered(formatQty(l.deliveredQty!, l.unit))),
              ]),
            ),
          ),
        if (r.lines.isEmpty) Text(l10n.requestNoLines),
        if (r.files.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l10n.requestFiles, style: theme.textTheme.titleMedium),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in r.files)
              ActionChip(
                avatar: Icon(f.kind == RequestFileKind.bill ? Icons.receipt_long_outlined : Icons.photo_outlined, size: 18),
                label: Text(switch (f.kind) {
                  RequestFileKind.photo => l10n.requestFilePhoto,
                  RequestFileKind.deliveryPhoto => l10n.requestFileDelivery,
                  RequestFileKind.bill => l10n.requestFileBill,
                }),
                onPressed: () async {
                  final url = await repo.signedUrl(f.path);
                  await launchUrl(Uri.parse(url));
                },
              ),
          ]),
        ],
      ]),
    );
  }
}

Future<String?> _textDialog(BuildContext context, String title, String label, String keyPrefix) {
  final c = TextEditingController();
  final l10n = AppLocalizations.of(context);
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: Key('$keyPrefix.reason'),
          controller: c,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.actionCancel)),
          FilledButton(
            key: Key('$keyPrefix.confirm'),
            onPressed: c.text.trim().isEmpty ? null : () => Navigator.pop(ctx, c.text.trim()),
            child: Text(l10n.actionSave),
          ),
        ],
      ),
    ),
  );
}

class _ApproveSheet extends StatefulWidget {
  const _ApproveSheet({required this.request});

  final MaterialRequest request;

  @override
  State<_ApproveSheet> createState() => _ApproveSheetState();
}

class _ApproveSheetState extends State<_ApproveSheet> {
  final _wrong = <String>{};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.requestApproveTitle(widget.request.displayNumber), style: Theme.of(context).textTheme.titleLarge),
        Text(l10n.requestApproveHelp),
        const SizedBox(height: 8),
        Flexible(
          child: ListView(shrinkWrap: true, children: [
            for (final l in widget.request.lines)
              ListTile(
                title: Text(l.itemName),
                subtitle: Text(l.ratePaise == null
                    ? formatQty(l.qty, l.unit)
                    : '${formatQty(l.qty, l.unit)} × ${formatInr(l.ratePaise!)}'),
                trailing: Wrap(spacing: 4, children: [
                  ChoiceChip(
                    key: Key('rate.${l.id}.approved'),
                    label: Text(l10n.requestRateOk),
                    selected: !_wrong.contains(l.id),
                    onSelected: (_) => setState(() => _wrong.remove(l.id)),
                  ),
                  ChoiceChip(
                    key: Key('rate.${l.id}.wrong'),
                    label: Text(l10n.requestRateWrongShort),
                    selected: _wrong.contains(l.id),
                    onSelected: (_) => setState(() => _wrong.add(l.id)),
                  ),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('approve.confirm'),
            onPressed: () => Navigator.pop(context, {for (final id in _wrong) id: LineRateStatus.wrong.db}),
            child: Text(l10n.requestApprove),
          ),
        ]),
      ]),
    );
  }
}

class _AssignSheet extends ConsumerStatefulWidget {
  const _AssignSheet({required this.request});

  final MaterialRequest request;

  @override
  ConsumerState<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends ConsumerState<_AssignSheet> {
  String? _rider;
  late final Map<String, String?> _vendors = {for (final l in widget.request.lines) l.id: l.vendorId};

  Future<void> _newVendor() async {
    final l10n = AppLocalizations.of(context);
    final name = await _textDialog(context, l10n.vendorNew, l10n.vendorName, 'vendor');
    if (name == null || !mounted) return;
    final id = await runMaterialsAction(
        context, () => ref.read(materialsRepositoryProvider).upsertVendor(widget.request.firmId, {'name': name}));
    if (id != null) ref.invalidate(vendorsProvider(widget.request.firmId));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final members = ref.watch(membersProvider(widget.request.firmId)).value ?? const [];
    final vendors = ref.watch(vendorsProvider(widget.request.firmId)).value ?? const <Vendor>[];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.requestAssign, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const Key('assign.rider'),
            isExpanded: true,
            initialValue: _rider,
            decoration: InputDecoration(labelText: l10n.requestRiderLabel),
            items: [for (final m in members) DropdownMenuItem(value: m.userId, child: Text(m.displayName))],
            onChanged: (v) => setState(() => _rider = v),
          ),
          const SizedBox(height: 12),
          for (final l in widget.request.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DropdownButtonFormField<String?>(
                key: Key('assign.vendor.${l.id}'),
                isExpanded: true,
                initialValue: vendors.any((v) => v.id == _vendors[l.id]) ? _vendors[l.id] : null,
                decoration: InputDecoration(labelText: l10n.requestVendorFor(l.itemName)),
                items: [
                  DropdownMenuItem(value: null, child: Text(l10n.requestNoVendor)),
                  for (final v in vendors) DropdownMenuItem(value: v.id, child: Text(v.name)),
                ],
                onChanged: (v) => setState(() => _vendors[l.id] = v),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(onPressed: _newVendor, icon: const Icon(Icons.add), label: Text(l10n.vendorNew)),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('assign.confirm'),
              onPressed: _rider == null
                  ? null
                  : () => Navigator.pop(context, (
                        _rider!,
                        {for (final e in _vendors.entries) if (e.value != null) e.key: e.value!},
                      )),
              child: Text(l10n.actionSave),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _DeliverySheet extends ConsumerStatefulWidget {
  const _DeliverySheet({required this.request});

  final MaterialRequest request;

  @override
  ConsumerState<_DeliverySheet> createState() => _DeliverySheetState();
}

class _DeliverySheetState extends ConsumerState<_DeliverySheet> {
  late final Map<String, TextEditingController> _qty = {
    for (final l in widget.request.lines) l.id: TextEditingController(text: formatQty(l.qty, '').trim().replaceAll(',', '')),
  };
  final _unavailable = <String>{};
  final _photos = <PickedFile>[];

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  num? _value(String lineId) {
    if (_unavailable.contains(lineId)) return 0;
    final t = _qty[lineId]!.text.trim();
    if (t == '0') return 0;
    return parseQty(t);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ok = _photos.isNotEmpty && widget.request.lines.every((l) => _value(l.id) != null);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.requestDeliver, style: Theme.of(context).textTheme.titleLarge),
          Text(l10n.requestDeliverHelp),
          for (final l in widget.request.lines)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Expanded(child: Text('${l.itemName}\n${l10n.requestOrdered(formatQty(l.qty, l.unit))}')),
                SizedBox(
                  width: 110,
                  child: TextField(
                    key: Key('deliver.qty.${l.id}'),
                    controller: _qty[l.id],
                    enabled: !_unavailable.contains(l.id),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: l10n.requestArrived, suffixText: l.unit),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Column(children: [
                  Switch(
                    key: Key('deliver.unavailable.${l.id}'),
                    value: _unavailable.contains(l.id),
                    onChanged: (v) => setState(() => v ? _unavailable.add(l.id) : _unavailable.remove(l.id)),
                  ),
                  Text(l10n.requestUnavailableShort, style: Theme.of(context).textTheme.labelSmall),
                ]),
              ]),
            ),
          const SizedBox(height: 12),
          Row(children: [
            OutlinedButton.icon(
              key: const Key('deliver.photo'),
              onPressed: () async {
                final picked = await ref.read(pickersProvider).photos(camera: true, max: 5);
                if (mounted) setState(() => _photos.addAll(picked));
              },
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(l10n.requestDeliveryPhoto),
            ),
            const SizedBox(width: 12),
            if (_photos.isNotEmpty) Text(l10n.progressPhotosChosen(_photos.length)),
          ]),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('deliver.confirm'),
              onPressed: ok
                  ? () => Navigator.pop(context, (
                        {
                          for (final l in widget.request.lines)
                            l.id: DeliveryInput(deliveredQty: _value(l.id)!, unavailable: _unavailable.contains(l.id)),
                        },
                        List.of(_photos),
                      ))
                  : null,
              child: Text(l10n.actionSave),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _BillSheet extends ConsumerStatefulWidget {
  const _BillSheet();

  @override
  ConsumerState<_BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends ConsumerState<_BillSheet> {
  BillType _type = BillType.gst;
  PaymentMode? _payment;
  final _photos = <PickedFile>[];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ok = _payment != null && (_type == BillType.none || _photos.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.requestBill, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final b in BillType.values)
            ChoiceChip(
              key: Key('bill.${b.db}'),
              label: Text(billTypeLabel(l10n, b)),
              selected: _type == b,
              onSelected: (_) => setState(() => _type = b),
            ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final p in PaymentMode.values)
            ChoiceChip(
              key: Key('pay.${p.db}'),
              label: Text(paymentModeLabel(l10n, p)),
              selected: _payment == p,
              onSelected: (_) => setState(() => _payment = p),
            ),
        ]),
        if (_type != BillType.none) ...[
          const SizedBox(height: 8),
          Row(children: [
            OutlinedButton.icon(
              key: const Key('bill.photo'),
              onPressed: () async {
                final picked = await ref.read(pickersProvider).photos(max: 5);
                if (mounted) setState(() => _photos.addAll(picked));
              },
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(l10n.requestBillPhoto),
            ),
            const SizedBox(width: 12),
            if (_photos.isNotEmpty) Text(l10n.progressPhotosChosen(_photos.length)),
          ]),
        ],
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('bill.confirm'),
            onPressed: ok ? () => Navigator.pop(context, (_type, _payment!, _type == BillType.none ? <PickedFile>[] : List.of(_photos))) : null,
            child: Text(l10n.actionSave),
          ),
        ]),
      ]),
    );
  }
}
