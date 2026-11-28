import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../data/auth_repository.dart';
import 'auth_error_text.dart';
import 'auth_shell.dart';

/// Second step of mobile sign-in: enter the 6-digit code sent to [phone].
class OtpPage extends ConsumerStatefulWidget {
  const OtpPage({super.key, required this.phone});

  final String phone;

  @override
  ConsumerState<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends ConsumerState<OtpPage> {
  static const _resendAfter = 30;

  final _code = TextEditingController();
  Timer? _timer;
  int _secondsLeft = _resendAfter;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
    _code.addListener(() => setState(() {}));
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = _resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft <= 1) t.cancel();
      if (mounted) setState(() => _secondsLeft = (_secondsLeft - 1).clamp(0, _resendAfter));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final complete = RegExp(r'^\d{6}$').hasMatch(_code.text);
    return AuthShell(
      title: l10n.otpTitle,
      subtitle: l10n.otpSentTo(widget.phone),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('otp.code'),
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofillHints: const [AutofillHints.oneTimeCode],
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(letterSpacing: 8),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('otp.verify'),
            onPressed: _busy || !complete
                ? null
                : () => _run(() => ref.read(authRepositoryProvider).verifyPhoneOtp(widget.phone, _code.text)),
            child: Text(l10n.actionVerify),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy || _secondsLeft > 0
                ? null
                : () => _run(() async {
                      await ref.read(authRepositoryProvider).sendPhoneOtp(widget.phone);
                      _startTimer();
                    }),
            child: Text(_secondsLeft > 0 ? l10n.otpResendIn(_secondsLeft) : l10n.actionResendCode),
          ),
          TextButton(onPressed: () => context.go('/sign-in'), child: Text(l10n.actionBackToSignIn)),
        ],
      ),
    );
  }
}
