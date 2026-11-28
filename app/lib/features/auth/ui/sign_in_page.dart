import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/validation/phone.dart';
import '../../../l10n/app_localizations.dart';
import '../data/auth_repository.dart';
import 'auth_error_text.dart';
import 'auth_shell.dart';

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key});

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  String? _phoneError;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showAuthError(context, authErrorText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithEmail() =>
      _run(() => ref.read(authRepositoryProvider).signInWithEmail(_email.text.trim(), _password.text));

  Future<void> _sendOtp() async {
    final phone = normalizeIndianPhone(_phone.text);
    if (phone == null) {
      setState(() => _phoneError = AppLocalizations.of(context).errorInvalidPhone);
      return;
    }
    setState(() => _phoneError = null);
    await _run(() async {
      await ref.read(authRepositoryProvider).sendPhoneOtp(phone);
      if (mounted) context.go(Uri(path: '/otp', queryParameters: {'phone': phone}).toString());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AuthShell(
      title: l10n.signInTitle,
      child: DefaultTabController(
        length: 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TabBar(tabs: [Tab(text: l10n.tabEmail), Tab(text: l10n.tabMobileOtp)]),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: TabBarView(
                children: [
                  _EmailTab(
                    email: _email,
                    password: _password,
                    busy: _busy,
                    onSubmit: _signInWithEmail,
                  ),
                  _OtpTab(phone: _phone, error: _phoneError, busy: _busy, onSend: _sendOtp),
                ],
              ),
            ),
            Row(children: [
              const Expanded(child: Divider()),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(l10n.orDivider)),
              const Expanded(child: Divider()),
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('signin.google'),
              onPressed: _busy ? null : () => _run(ref.read(authRepositoryProvider).signInWithGoogle),
              icon: const Icon(Icons.account_circle_outlined),
              label: Text(l10n.actionContinueWithGoogle),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(onPressed: () => context.go('/sign-up'), child: Text(l10n.actionCreateAccount)),
                TextButton(onPressed: () => context.go('/forgot-password'), child: Text(l10n.actionForgotPassword)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmailTab extends StatelessWidget {
  const _EmailTab({required this.email, required this.password, required this.busy, required this.onSubmit});

  final TextEditingController email;
  final TextEditingController password;
  final bool busy;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('signin.email'),
            controller: email,
            decoration: InputDecoration(labelText: l10n.fieldEmail),
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('signin.password'),
            controller: password,
            decoration: InputDecoration(labelText: l10n.fieldPassword),
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => onSubmit(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('signin.submitEmail'),
            onPressed: busy ? null : onSubmit,
            child: Text(l10n.actionSignIn),
          ),
        ],
      ),
    );
  }
}

class _OtpTab extends StatelessWidget {
  const _OtpTab({required this.phone, required this.error, required this.busy, required this.onSend});

  final TextEditingController phone;
  final String? error;
  final bool busy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('signin.phone'),
          controller: phone,
          decoration: InputDecoration(labelText: l10n.fieldMobile, prefixText: '+91 ', errorText: error),
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          onSubmitted: (_) => onSend(),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('signin.sendOtp'),
          onPressed: busy ? null : onSend,
          child: Text(l10n.actionSendCode),
        ),
      ],
    );
  }
}
