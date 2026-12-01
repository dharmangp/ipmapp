import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/money/money.dart';
import '../../../core/money/quantity.dart';
import '../../../l10n/app_localizations.dart';
import '../../accounts/state/accounts_providers.dart' show currentUserIdProvider;
import '../../materials/models/catalog.dart';
import '../../materials/state/materials_providers.dart' show vendorsProvider;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../team/state/team_providers.dart';
import '../data/transport_repository.dart';
import '../models/transport.dart';
import '../state/transport_providers.dart';
import 'transport_labels.dart';

/// One transport request: status steps, details, proof photos and the actions the caller may take now.
class TransportDetailPage extends ConsumerWidget {
  const TransportDetailPage({super.key, required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final value = ref.watch(transportRequestProvider((firmId, requestId)));
    return Scaffold(
      appBar: AppBar(title: Text(value.value?.numberLabel ?? l10n.transportTitle)),
      body: asyncBody(context, value, (r) => _Body(r: r),
          onRetry: () => ref.invalidate(transportRequestProvider((firmId, requestId)))),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.r});

  final TransportRequest r;

  Future<void> _act(BuildContext context, WidgetRef ref, Future<void> Function() action) =>
      runMaterialsAction(context, action, after: () => refreshTransport(ref));

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final reason = await _reasonDialog(context, l10n.transportRejectTitle, l10n.transportRejectReason);
    if (reason == null || !context.mounted) return;
    await _act(context, ref, () => ref.read(transportRepositoryProvider).decideTransportRequest(r.id, false, reason));
  }

  Future<void> _assign(BuildContext context, WidgetRef ref) async {
    final result = await showModalBottomSheet<(String, String?, int?)>(
        context: context, isScrollControlled: true, builder: (_) => _AssignSheet(r: r));
    if (result == null || !context.mounted) return;
    await _act(context, ref, () => ref.read(transportRepositoryProvider).assignTransport(r.id, result.$1, result.$2, result.$3));
  }

  Future<void> _photos(BuildContext context, WidgetRef ref, {required bool drop}) async {
    final l10n = AppLocalizations.of(context);
    final picked = await showModalBottomSheet<List<PickedFile>>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _PhotoSheet(title: drop ? l10n.transportCompleted : l10n.transportPickedUp));
    if (picked == null || picked.isEmpty || !context.mounted) return;
    final repo = ref.read(transportRepositoryProvider);
    await _act(context, ref, () async {
      final paths = [for (final p in picked) await repo.uploadTransportPhoto(r.firmId, r.id, p.bytes)];
      if (drop) {
        await repo.completeTransport(r.id, paths);
      } else {
        await repo.startTransport(r.id, paths);
      }
    });
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.transportCancelTitle(r.numberLabel)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionBack)),
          FilledButton(key: const Key('cancel.confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.transportCancel)),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    await _act(context, ref, () => ref.read(transportRepositoryProvider).cancelTransport(r.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final repo = ref.read(transportRepositoryProvider);
    final me = ref.watch(currentUserIdProvider);
    final approve = ref.watch(myPermissionProvider('approvals.approve')).value ?? false;
    final buy = ref.watch(myPermissionProvider('materials.buy')).value ?? false;
    final raiser = r.mine || (me != null && me == r.requestedBy);
    final rider = me != null && me == r.riderId;
    final s = r.status;
    final date = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    final time = DateFormat('d MMM y, h:mm a', Localizations.localeOf(context).toLanguageTag());

    final actions = <Widget>[
      if (s == TransportStatus.draft && raiser) ...[
        OutlinedButton.icon(
          key: const Key('transport.edit'),
          onPressed: () => context.go('/transport/${r.id}/edit'),
          icon: const Icon(Icons.edit_outlined),
          label: Text(l10n.transportEdit),
        ),
        FilledButton(
            key: const Key('transport.submitDraft'),
            onPressed: () => _act(context, ref, () => repo.submitTransportRequest(r.id)),
            child: Text(l10n.transportSubmit)),
      ],
      if (s == TransportStatus.pendingApproval && approve) ...[
        FilledButton(
            key: const Key('transport.approve'),
            onPressed: () => _act(context, ref, () => repo.decideTransportRequest(r.id, true, null)),
            child: Text(l10n.transportApprove)),
        OutlinedButton(key: const Key('transport.reject'), onPressed: () => _reject(context, ref), child: Text(l10n.transportReject)),
      ],
      if ((s == TransportStatus.approved || s == TransportStatus.assigned) && buy)
        FilledButton(
            key: const Key('transport.assign'),
            onPressed: () => _assign(context, ref),
            child: Text(s == TransportStatus.assigned ? l10n.transportReassign : l10n.transportAssign)),
      if (s == TransportStatus.assigned && (rider || buy))
        FilledButton(
            key: const Key('transport.pickup'),
            onPressed: () => _photos(context, ref, drop: false),
            child: Text(l10n.transportPickedUp)),
      if (s == TransportStatus.inProgress && (rider || buy))
        FilledButton(
            key: const Key('transport.complete'),
            onPressed: () => _photos(context, ref, drop: true),
            child: Text(l10n.transportCompleted)),
      if ((s == TransportStatus.draft || s == TransportStatus.pendingApproval) && raiser ||
          (s == TransportStatus.pendingApproval || s == TransportStatus.approved || s == TransportStatus.assigned) &&
              (approve || buy))
        TextButton(key: const Key('transport.cancel'), onPressed: () => _cancel(context, ref), child: Text(l10n.transportCancel)),
    ];

    final step = TransportStatus.flow.indexOf(s);
    final facts = <String>[
      if (r.fromLocation != null || r.toLocation != null) '${r.fromLocation ?? '?'} → ${r.toLocation ?? '?'}',
      if (r.qty != null) l10n.transportQtyValue(formatQty(r.qty!, '').trim()),
      if (r.days != null) l10n.transportDaysValue(formatQty(r.days!, '').trim()),
      l10n.transportNeededOn(date.format(r.neededOn)),
      if (r.activityName != null) l10n.transportForActivity(r.activityName!),
      if (r.requestedByName != null) l10n.transportRaisedBy(r.requestedByName!),
      if (r.vendorName != null) l10n.transportVendor(r.vendorName!),
      if (r.riderName != null) l10n.transportRider(r.riderName!),
      if (r.amountPaise != null) l10n.transportAmount(formatInr(r.amountPaise!)),
      if (r.pickedUpAt != null) l10n.transportPickedUpAt(time.format(r.pickedUpAt!)),
      if (r.completedAt != null) l10n.transportCompletedAt(time.format(r.completedAt!)),
    ];

    Widget photos(String title, List<String> paths) => paths.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final p in paths) _Thumb(path: p)]),
            ]),
          );

    return RefreshIndicator(
      onRefresh: () async => refreshTransport(ref),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          Chip(label: Text(transportStatusLabel(l10n, s))),
          Chip(label: Text(transportKindLabel(l10n, r.kind))),
        ]),
        const SizedBox(height: 8),
        Text(r.title, style: theme.textTheme.titleLarge),
        Text(r.projectName),
        if (r.details != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(r.details!)),
        const SizedBox(height: 8),
        for (final f in facts) Text(f),
        if (r.rejectReason != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l10n.transportRejectedBecause(r.rejectReason!), style: TextStyle(color: theme.colorScheme.error)),
          ),
        if (step >= 0) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 4, runSpacing: 4, children: [
            for (var i = 0; i < TransportStatus.flow.length; i++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(i <= step ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 16, color: i <= step ? theme.colorScheme.primary : theme.colorScheme.outline),
                const SizedBox(width: 2),
                Text(transportStatusLabel(l10n, TransportStatus.flow[i]), style: theme.textTheme.bodySmall),
                if (i < TransportStatus.flow.length - 1) const Icon(Icons.chevron_right, size: 16),
              ]),
          ]),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
        photos(l10n.transportPickupPhotos, r.pickupPhotos),
        photos(l10n.transportDropPhotos, r.dropPhotos),
      ]),
    );
  }
}

class _Thumb extends ConsumerWidget {
  const _Thumb({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(transportPhotoUrlProvider(path)).value;
    return InkWell(
      onTap: url == null ? null : () => launchUrl(Uri.parse(url)),
      child: SizedBox(
        width: 88,
        height: 88,
        child: url == null
            ? const ColoredBox(color: Colors.black12, child: Icon(Icons.photo_outlined))
            : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined)),
      ),
    );
  }
}

Future<String?> _reasonDialog(BuildContext context, String title, String label) {
  final c = TextEditingController();
  final l10n = AppLocalizations.of(context);
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const Key('reject.reason'),
          controller: c,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.actionCancel)),
          FilledButton(
            key: const Key('reject.confirm'),
            onPressed: c.text.trim().isEmpty ? null : () => Navigator.pop(ctx, c.text.trim()),
            child: Text(l10n.actionSave),
          ),
        ],
      ),
    ),
  );
}

/// Pick a vendor, an optional rider and the agreed amount.
class _AssignSheet extends ConsumerStatefulWidget {
  const _AssignSheet({required this.r});

  final TransportRequest r;

  @override
  ConsumerState<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends ConsumerState<_AssignSheet> {
  late String? _vendor = widget.r.vendorId;
  late String? _rider = widget.r.riderId;
  late final _amount = TextEditingController(
      text: widget.r.amountPaise == null ? '' : (widget.r.amountPaise! / 100).toStringAsFixed(widget.r.amountPaise! % 100 == 0 ? 0 : 2));

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _paise => _amount.text.trim().isEmpty ? null : rupeesToPaise(_amount.text);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vendors = ref.watch(vendorsProvider(widget.r.firmId)).value ?? const <Vendor>[];
    final members = ref.watch(membersProvider(widget.r.firmId)).value ?? const [];
    final amountOk = _amount.text.trim().isEmpty || (_paise != null && _paise! >= 0);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.transportAssignTitle(widget.r.numberLabel), style: Theme.of(context).textTheme.titleLarge),
        DropdownButtonFormField<String>(
          key: const Key('assign.vendor'),
          initialValue: vendors.any((v) => v.id == _vendor) ? _vendor : null,
          decoration: InputDecoration(labelText: l10n.transportVendorLabel),
          items: [for (final v in vendors) DropdownMenuItem(value: v.id, child: Text(v.name))],
          onChanged: (v) => setState(() => _vendor = v),
        ),
        DropdownButtonFormField<String?>(
          key: const Key('assign.rider'),
          initialValue: members.any((m) => m.userId == _rider) ? _rider : null,
          decoration: InputDecoration(labelText: l10n.transportRiderLabel),
          items: [
            DropdownMenuItem<String?>(value: null, child: Text(l10n.transportNoRider)),
            for (final m in members) DropdownMenuItem<String?>(value: m.userId, child: Text(m.displayName)),
          ],
          onChanged: (v) => setState(() => _rider = v),
        ),
        TextField(
          key: const Key('assign.amount'),
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: l10n.transportAmountLabel, prefixText: '₹ '),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('assign.confirm'),
          onPressed: _vendor == null || !amountOk ? null : () => Navigator.pop(context, (_vendor!, _rider, _paise)),
          child: Text(l10n.transportAssign),
        ),
      ]),
    );
  }
}

/// Take at least one proof photo; pops the picked photos.
class _PhotoSheet extends ConsumerStatefulWidget {
  const _PhotoSheet({required this.title});

  final String title;

  @override
  ConsumerState<_PhotoSheet> createState() => _PhotoSheetState();
}

class _PhotoSheetState extends ConsumerState<_PhotoSheet> {
  final _photos = <PickedFile>[];

  Future<void> _add() async {
    final picked = await ref.read(pickersProvider).photos(camera: true, max: 5 - _photos.length);
    if (mounted) setState(() => _photos.addAll(picked));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
        Text(l10n.transportPhotoHelp),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in _photos)
            SizedBox(width: 72, height: 72, child: Image.memory(p.bytes, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.photo))),
          if (_photos.length < 5)
            OutlinedButton.icon(
              key: const Key('photos.add'),
              onPressed: _add,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(l10n.transportAddPhoto),
            ),
        ]),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('photos.save'),
          onPressed: _photos.isEmpty ? null : () => Navigator.pop(context, List<PickedFile>.of(_photos)),
          child: Text(l10n.actionSave),
        ),
      ]),
    );
  }
}
