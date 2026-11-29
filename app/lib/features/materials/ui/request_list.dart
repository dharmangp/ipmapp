import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../team/state/team_providers.dart';
import '../data/materials_repository.dart';
import '../models/request.dart';
import '../state/materials_providers.dart';
import 'materials_helpers.dart';
import 'materials_labels.dart';

/// Requests with filter chips (Mine, To approve, To buy, My deliveries, All). With [projectId] only that
/// project's requests are shown. Row keys: `request.<id>`.
class RequestList extends ConsumerStatefulWidget {
  const RequestList({super.key, this.projectId, this.initialFilter = RequestFilter.all, this.showChips = true});

  final String? projectId;
  final String initialFilter;
  final bool showChips;

  @override
  ConsumerState<RequestList> createState() => _RequestListState();
}

class _RequestListState extends ConsumerState<RequestList> {
  late String _filter = widget.initialFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final canApprove = ref.watch(myPermissionProvider('approvals.approve')).value ?? false;
    final canBuy = ref.watch(myPermissionProvider('materials.buy')).value ?? false;
    final requests = ref.watch(requestsProvider((firmId, _filter)));

    final chips = <(String, String)>[
      (RequestFilter.all, l10n.requestFilterAll),
      (RequestFilter.mine, l10n.requestFilterMine),
      if (canApprove) (RequestFilter.toApprove, l10n.requestFilterToApprove),
      if (canBuy) (RequestFilter.toBuy, l10n.requestFilterToBuy),
      (RequestFilter.deliveries, l10n.requestFilterDeliveries),
    ];

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(requestsProvider((firmId, _filter))),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        if (widget.showChips)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in chips)
              ChoiceChip(
                key: Key('filter.${c.$1}'),
                label: Text(c.$2),
                selected: _filter == c.$1,
                onSelected: (_) => setState(() => _filter = c.$1),
              ),
          ]),
        const SizedBox(height: 8),
        asyncBody(context, requests, (rows) {
          final shown = [
            for (final r in rows)
              if (widget.projectId == null || r.location.projectId == widget.projectId) r,
          ];
          if (shown.isEmpty) {
            return Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(l10n.requestListEmpty)));
          }
          return Column(children: [for (final r in shown) _row(context, l10n, r)]);
        }, onRetry: () => ref.invalidate(requestsProvider((firmId, _filter)))),
      ]),
    );
  }

  Widget _row(BuildContext context, AppLocalizations l10n, MaterialRequestSummary r) {
    final waiting = r.status == RequestStatus.pendingApproval && r.waitingDays >= 2;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        key: Key('request.${r.id}'),
        leading: Icon(r.kind == RequestKind.photo ? Icons.photo_camera_outlined : Icons.inventory_2_outlined),
        title: Text('${r.displayNumber} · ${r.locationName}'),
        subtitle: Text([
          requestStatusLabel(l10n, r.status),
          l10n.requestLineCount(r.lineCount),
          if ((r.totalPaise ?? 0) > 0) formatInr(r.totalPaise!),
          if (r.requestedByName != null) r.requestedByName!,
        ].join(' · ')),
        trailing: waiting
            ? Chip(
                label: Text(l10n.requestWaitingDays(r.waitingDays)),
                backgroundColor: Theme.of(context).colorScheme.errorContainer,
              )
            : (r.urgency == RequestUrgency.normal ? null : Text(urgencyLabel(l10n, r.urgency))),
        onTap: () => context.go('/materials/requests/${r.id}'),
      ),
    );
  }
}
