import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/brand_lockup.dart';
import '../../../l10n/app_localizations.dart';
import '../state/session_controller.dart';

/// Shown while the session loads; offers retry when loading failed.
class SplashPage extends ConsumerWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    final failed = session.loadError != null;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandLockup(markHeight: 96),
              const SizedBox(height: 32),
              if (!failed)
                const CircularProgressIndicator()
              else ...[
                Text(l10n.splashLoadError, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => ref.read(sessionControllerProvider.notifier).reload(),
                  child: Text(l10n.actionRetry),
                ),
                TextButton(
                  onPressed: () => ref.read(sessionControllerProvider.notifier).signOut(),
                  child: Text(l10n.actionSignOut),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
