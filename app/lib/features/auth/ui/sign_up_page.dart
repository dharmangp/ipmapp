import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/validation/email.dart';
import '../../../core/validation/gstin.dart';
import '../../../core/validation/phone.dart';
import '../../../l10n/app_localizations.dart';
import '../data/auth_repository.dart';
import 'auth_error_text.dart';
import 'auth_shell.dart';

class SignUpPage extends ConsumerStatefulWidget {
  const SignUpPage({super.key});

  @override
  ConsumerState<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends ConsumerState<SignUpPage> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _firmName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _gstin = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  List<TextEditingController> get _all => [_fullName, _firmName, _email, _phone, _gstin, _password, _confirm];

  @override
  void initState() {
    super.initState();
    for (final c in _all) {
      c.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged() => setState(() {});

  String? _nameRule(AppLocalizations l10n, String v) {
    final t = v.trim();
    if (t.isEmpty) return l10n.errorRequired;
    if (t.length < 2 || t.length > 120) return l10n.errorNameLength;
    return null;
  }

  String? _emailRule(AppLocalizations l10n, String v) =>
      v.trim().isEmpty ? l10n.errorRequired : (isValidEmail(v) ? null : l10n.errorInvalidEmail);

  String? _phoneRule(AppLocalizations l10n, String v) =>
      v.trim().isEmpty ? l10n.errorRequired : (normalizeIndianPhone(v) == null ? l10n.errorInvalidPhone : null);

  String? _gstinRule(AppLocalizations l10n, String v) =>
      v.trim().isEmpty || isValidGstin(v) ? null : l10n.errorInvalidGstin;

  String? _passwordRule(AppLocalizations l10n, String v) =>
      v.isEmpty ? l10n.errorRequired : (v.length < 8 ? l10n.errorPasswordShort : null);

  String? _confirmRule(AppLocalizations l10n, String v) => v != _password.text ? l10n.errorPasswordMismatch : null;

  bool _isValid(AppLocalizations l10n) =>
      _nameRule(l10n, _fullName.text) == null &&
      _nameRule(l10n, _firmName.text) == null &&
      _emailRule(l10n, _email.text) == null &&
      _phoneRule(l10n, _phone.text) == null &&
      _gstinRule(l10n, _gstin.text) == null &&
      _passwordRule(l10n, _password.text) == null &&
      _confirmRule(l10n, _confirm.text) == null;

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).signUpWithEmail(
            fullName: _fullName.text.trim(),
            firmName: _firmName.text.trim(),
            email: _email.text.trim(),
            phone: normalizeIndianPhone(_phone.text)!,
            gstin: _gstin.text.trim().isEmpty ? null : normalizeGstin(_gstin.text),
            password: _password.text,
          );
      if (mounted) context.go('/check-email');
    } catch (e) {
      if (mounted) showAuthError(context, authErrorText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget field(String key, TextEditingController c, String label, String? Function(String) rule,
            {TextInputType? keyboard, bool obscure = false, List<String>? autofill, TextCapitalization? caps}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextFormField(
            key: Key('signup.$key'),
            controller: c,
            decoration: InputDecoration(labelText: label),
            keyboardType: keyboard,
            obscureText: obscure,
            autofillHints: autofill,
            textCapitalization: caps ?? TextCapitalization.none,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (v) => rule(v ?? ''),
          ),
        );

    return AuthShell(
      title: l10n.signUpTitle,
      subtitle: l10n.signUpTrialNote,
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field('fullName', _fullName, l10n.fieldFullName, (v) => _nameRule(l10n, v),
                  autofill: const [AutofillHints.name], caps: TextCapitalization.words),
              field('firmName', _firmName, l10n.fieldFirmName, (v) => _nameRule(l10n, v),
                  autofill: const [AutofillHints.organizationName], caps: TextCapitalization.words),
              field('email', _email, l10n.fieldEmail, (v) => _emailRule(l10n, v),
                  keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email]),
              field('phone', _phone, l10n.fieldMobile, (v) => _phoneRule(l10n, v),
                  keyboard: TextInputType.phone, autofill: const [AutofillHints.telephoneNumber]),
              field('gstin', _gstin, l10n.fieldGstinOptional, (v) => _gstinRule(l10n, v),
                  caps: TextCapitalization.characters),
              field('password', _password, l10n.fieldPassword, (v) => _passwordRule(l10n, v),
                  obscure: true, autofill: const [AutofillHints.newPassword]),
              field('confirm', _confirm, l10n.fieldConfirmPassword, (v) => _confirmRule(l10n, v), obscure: true),
              const SizedBox(height: 4),
              FilledButton(
                key: const Key('signup.submit'),
                onPressed: _busy || !_isValid(l10n) ? null : _submit,
                child: _busy
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(l10n.actionCreateFirmAndTrial),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: () => context.go('/sign-in'), child: Text(l10n.actionHaveAccount)),
            ],
          ),
        ),
      ),
    );
  }
}
