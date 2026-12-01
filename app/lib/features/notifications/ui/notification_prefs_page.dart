import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../data/notifications_repository.dart';
import '../models/notification.dart';
import '../state/notifications_providers.dart';
import 'notification_labels.dart';

/// In-app and email switches per alert category. In-app off silences the category entirely (email too).
class NotificationPrefsPage extends ConsumerStatefulWidget {
  const NotificationPrefsPage({super.key});

  @override
  ConsumerState<NotificationPrefsPage> createState() => _NotificationPrefsPageState();
}

class _NotificationPrefsPageState extends ConsumerState<NotificationPrefsPage> {
  /// Switches flipped on this page, shown at once while the save runs.
  final _local = <AlertKind, NotificationPref>{};

  Future<void> _set(String firmId, NotificationPref p) async {
    setState(() => _local[p.kind] = p);
    await runMaterialsAction(
      context,
      () => ref.read(notificationsRepositoryProvider).setNotificationPref(firmId, p.kind, p.inApp, p.email),
      after: () => ref.invalidate(notificationPrefsProvider(firmId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.notificationSettings)),
      body: asyncBody(
        context,
        ref.watch(notificationPrefsProvider(firmId)),
        (prefs) => ListView(padding: const EdgeInsets.all(16), children: [
          Text(l10n.notificationSettingsHelp),
          const SizedBox(height: 8),
          for (final server in prefs)
            Builder(builder: (context) {
              final p = _local[server.kind] ?? server;
              final k = p.kind.db;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    ListTile(title: Text(alertKindLabel(l10n, p.kind), style: Theme.of(context).textTheme.titleMedium)),
                    SwitchListTile(
                      key: Key('pref.$k.in_app'),
                      dense: true,
                      title: Text(l10n.notificationInApp),
                      value: p.inApp,
                      onChanged: (v) => _set(firmId, NotificationPref(kind: p.kind, inApp: v, email: p.email)),
                    ),
                    SwitchListTile(
                      key: Key('pref.$k.email'),
                      dense: true,
                      title: Text(l10n.notificationEmail),
                      subtitle: p.inApp ? null : Text(l10n.notificationEmailNeedsInApp),
                      value: p.email && p.inApp,
                      onChanged: p.inApp ? (v) => _set(firmId, NotificationPref(kind: p.kind, inApp: p.inApp, email: v)) : null,
                    ),
                  ]),
                ),
              );
            }),
        ]),
        onRetry: () => ref.invalidate(notificationPrefsProvider(firmId)),
      ),
    );
  }
}
