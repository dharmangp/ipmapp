import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../state/session_controller.dart';

/// Lets someone in two or more firms switch between them. Hidden otherwise.
class FirmSwitcher extends ConsumerWidget {
  const FirmSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    if (session.firms.length < 2) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return PopupMenuButton<String>(
      key: const Key('firmSwitcher'),
      tooltip: l10n.switchFirm,
      icon: const Icon(Icons.swap_horiz),
      initialValue: session.activeFirmId,
      onSelected: (id) async {
        await ref.read(sessionControllerProvider.notifier).selectFirm(id);
        if (context.mounted) context.go('/');
      },
      itemBuilder: (_) => [
        for (final f in session.firms)
          CheckedPopupMenuItem(value: f.id, checked: f.id == session.activeFirmId, child: Text(f.name)),
      ],
    );
  }
}
