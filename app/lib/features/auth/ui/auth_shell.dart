import 'package:material_ui/material_ui.dart';

/// Centered card with the logo, used by every signed-out screen.
class AuthShell extends StatelessWidget {
  const AuthShell({super.key, required this.title, this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset('assets/brand/logo.png', height: 96, semanticLabel: 'IPMAPP'),
                  const SizedBox(height: 24),
                  Text(title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                  if (subtitle != null) ...[
                    const SizedBox(height: 8),
                    Text(subtitle!, style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(padding: const EdgeInsets.all(20), child: child),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows an error from a failed auth call: our own codes, Supabase auth messages, or a generic text.
void showAuthError(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
