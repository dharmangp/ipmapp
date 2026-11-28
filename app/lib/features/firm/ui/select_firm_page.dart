import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../auth/ui/auth_shell.dart';
import '../state/session_controller.dart';
import 'role_labels.dart';

class SelectFirmPage extends ConsumerWidget {
  const SelectFirmPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    return AuthShell(
      title: l10n.selectFirmTitle,
      subtitle: l10n.selectFirmBody,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final f in session.firms)
            ListTile(
              key: Key('selectFirm.${f.id}'),
              leading: const Icon(Icons.business_outlined),
              title: Text(f.name),
              subtitle: Text(rolesLabel(l10n, f.roles)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await ref.read(sessionControllerProvider.notifier).selectFirm(f.id);
                if (context.mounted) context.go('/');
              },
            ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => ref.read(sessionControllerProvider.notifier).signOut(),
            child: Text(l10n.actionSignOut),
          ),
        ],
      ),
    );
  }
}
