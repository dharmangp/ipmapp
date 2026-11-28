import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import 'auth_shell.dart';

/// Shown after sign-up: the account exists once the email link is opened.
class CheckEmailPage extends StatelessWidget {
  const CheckEmailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AuthShell(
      title: l10n.checkEmailTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.mark_email_read_outlined, size: 48),
          const SizedBox(height: 12),
          Text(l10n.checkEmailBody, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => context.go('/sign-in'), child: Text(l10n.actionBackToSignIn)),
        ],
      ),
    );
  }
}
