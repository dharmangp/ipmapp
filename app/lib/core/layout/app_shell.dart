import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/firm/models/app_role.dart';
import '../../features/firm/state/session_controller.dart';
import '../../features/firm/ui/firm_switcher.dart';
import '../../features/notifications/ui/inbox_bell.dart';
import '../../features/team/state/team_providers.dart';
import '../../l10n/app_localizations.dart';
import 'adaptive_scaffold.dart';

/// The signed-in frame: navigation, firm name, firm switcher and sign-out.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);

    final roles = session.activeFirm?.roles ?? const <AppRole>[];
    final clientOnly = roles.isNotEmpty && roles.every((r) => r == AppRole.client);
    final items = <(String path, NavDestination dest)>[
      ('/', NavDestination(icon: Icons.home_outlined, selectedIcon: Icons.home, label: l10n.navHome)),
      if (!clientOnly) ...[
        ('/projects', NavDestination(icon: Icons.architecture_outlined, selectedIcon: Icons.architecture, label: l10n.navProjects)),
        ('/materials', NavDestination(icon: Icons.inventory_2_outlined, selectedIcon: Icons.inventory_2, label: l10n.navMaterials)),
      ],
      if (session.activeFirm?.roles.any((r) => r.isCore) ?? false)
        ('/labour', NavDestination(icon: Icons.engineering_outlined, selectedIcon: Icons.engineering, label: l10n.navLabour)),
      if (session.activeFirm?.roles.any((r) => r.isCore && r != AppRole.rider) ?? false)
        (
          '/money',
          NavDestination(icon: Icons.account_balance_wallet_outlined, selectedIcon: Icons.account_balance_wallet, label: l10n.navMoney),
        ),
      if (session.activeFirm?.roles.any((r) => r == AppRole.labour || r == AppRole.contractor) ?? false)
        ('/me/attendance', NavDestination(icon: Icons.fingerprint_outlined, selectedIcon: Icons.fingerprint, label: l10n.navMyAttendance)),
      if (ref.watch(myPermissionProvider('leads.manage')).value ?? false)
        ('/leads', NavDestination(icon: Icons.contact_phone_outlined, selectedIcon: Icons.contact_phone, label: l10n.navLeads)),
      if (session.activeFirm?.roles.any((r) => r.isCore && r != AppRole.rider) ?? false)
        ('/reports', NavDestination(icon: Icons.summarize_outlined, selectedIcon: Icons.summarize, label: l10n.navReports)),
      if (!clientOnly) ('/team', NavDestination(icon: Icons.group_outlined, selectedIcon: Icons.group, label: l10n.navTeam)),
      if (session.isPlatformAdmin)
        (
          '/owner',
          NavDestination(icon: Icons.admin_panel_settings_outlined, selectedIcon: Icons.admin_panel_settings, label: l10n.navOwnerConsole),
        ),
    ];
    var selected = 0;
    for (var i = 1; i < items.length; i++) {
      if (location == items[i].$1 || location.startsWith('${items[i].$1}/')) selected = i;
    }

    return AdaptiveScaffold(
      title: Text(session.activeFirm?.name ?? l10n.appTitle),
      destinations: [for (final i in items) i.$2],
      selectedIndex: selected,
      onSelect: (i) => context.go(items[i].$1),
      actions: [
        const InboxBell(),
        const FirmSwitcher(),
        PopupMenuButton<String>(
          key: const Key('accountMenu'),
          icon: const Icon(Icons.account_circle_outlined),
          onSelected: (v) {
            if (v == 'signOut') ref.read(sessionControllerProvider.notifier).signOut();
            if (v == 'firm') context.push('/settings/firm');
            if (v == 'notifications') context.push('/settings/notifications');
          },
          itemBuilder: (_) => [
            if (session.activeFirm?.roles.contains(AppRole.admin) ?? false) PopupMenuItem(value: 'firm', child: Text(l10n.firmSettings)),
            PopupMenuItem(value: 'notifications', child: Text(l10n.notificationSettings)),
            PopupMenuItem(value: 'signOut', child: Text(l10n.actionSignOut)),
          ],
        ),
      ],
      body: child,
    );
  }
}
