import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../data/notifications_repository.dart';
import '../models/notification.dart';
import '../state/notifications_providers.dart';
import 'notification_labels.dart';

IconData _icon(AlertKind k) => switch (k) {
      AlertKind.budgetCrossed => Icons.account_balance_wallet_outlined,
      AlertKind.offSitePunch => Icons.wrong_location_outlined,
      AlertKind.missedPunchOut => Icons.timer_off_outlined,
      AlertKind.lowStock => Icons.inventory_2_outlined,
      AlertKind.overdueSnag => Icons.build_circle_outlined,
      AlertKind.leadFollowUp => Icons.phone_callback_outlined,
      AlertKind.approvalPending => Icons.how_to_vote_outlined,
      AlertKind.approvalOverdue => Icons.hourglass_bottom,
    };

/// The caller's notifications, newest first; unread ones in bold. A tap marks it read and opens its link.
class InboxPage extends ConsumerWidget {
  const InboxPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final key = (firmId, false);
    final repo = ref.read(notificationsRepositoryProvider);
    final when = DateFormat('d MMM, h:mm a', Localizations.localeOf(context).toLanguageTag());
    void refresh() {
      ref.invalidate(notificationsProvider);
      ref.invalidate(unreadCountProvider);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.inboxTitle),
        actions: [
          TextButton(
            key: const Key('inbox.markAll'),
            onPressed: () => runMaterialsAction(context, () => repo.markAllRead(firmId), after: refresh),
            child: Text(l10n.inboxMarkAllRead),
          ),
          IconButton(
            key: const Key('inbox.settings'),
            tooltip: l10n.notificationSettings,
            onPressed: () => context.go('/settings/notifications'),
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => refresh(),
        child: asyncBody(
          context,
          ref.watch(notificationsProvider(key)),
          (rows) => rows.isEmpty
              ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(l10n.inboxEmpty))])
              : ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final n = rows[i];
                    return ListTile(
                      key: Key('inbox.row.${n.id}'),
                      leading: Icon(_icon(n.kind)),
                      title: Text(n.title, style: n.unread ? const TextStyle(fontWeight: FontWeight.w700) : null),
                      subtitle: Text([
                        if (n.body != null && n.body!.isNotEmpty) n.body!,
                        '${alertKindLabel(l10n, n.kind)} · ${when.format(n.createdAt)}',
                      ].join('\n')),
                      isThreeLine: n.body != null && n.body!.isNotEmpty,
                      trailing: n.unread ? const Icon(Icons.circle, size: 10) : null,
                      onTap: () async {
                        final router = GoRouter.of(context);
                        if (n.unread) {
                          await runMaterialsAction(context, () => repo.markRead([n.id]), after: refresh);
                        }
                        if (n.link != null && n.link!.startsWith('/')) router.go(n.link!);
                      },
                    );
                  },
                ),
          onRetry: () => ref.invalidate(notificationsProvider(key)),
        ),
      ),
    );
  }
}
