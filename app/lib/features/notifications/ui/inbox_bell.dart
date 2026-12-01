import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../state/notifications_providers.dart';

/// The app-bar bell with the live unread count (hidden at 0, "9+" above 9). Opens the inbox.
class InboxBell extends ConsumerWidget {
  const InboxBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = ref.watch(sessionControllerProvider).activeFirm?.id;
    if (firmId == null) return const SizedBox.shrink();
    final n = ref.watch(unreadCountProvider(firmId)).value ?? 0;
    return IconButton(
      key: const Key('inbox.bell'),
      tooltip: l10n.inboxTitle,
      onPressed: () => context.go('/inbox'),
      icon: Badge(
        isLabelVisible: n > 0,
        label: Text(n > 9 ? '9+' : '$n'),
        child: Icon(n > 0 ? Icons.notifications : Icons.notifications_none_outlined),
      ),
    );
  }
}
