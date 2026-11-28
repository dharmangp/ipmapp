// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'IPMAPP';

  @override
  String get errorNotAuthorized => 'You don\'t have permission to do that.';

  @override
  String get errorFirmReadOnly =>
      'This workspace is read-only. Renew your plan to make changes.';

  @override
  String get errorCoreSeatLimitReached =>
      'Your plan\'s core-user limit is reached. Add a seat or upgrade.';

  @override
  String get errorLastAdmin => 'A firm needs at least one admin.';

  @override
  String get errorInvalidGstin =>
      'That GSTIN is not valid. Check the 15 characters.';

  @override
  String get errorInvalidPhone => 'Enter a 10-digit Indian mobile number.';

  @override
  String get errorInvalidInput => 'Some details are missing or not valid.';

  @override
  String get errorNetwork =>
      'No connection. Check your internet and try again.';

  @override
  String get errorUnknown => 'Something went wrong. Please try again.';

  @override
  String get errorRequired => 'Required';

  @override
  String get errorInvalidEmail => 'Enter a valid email address.';

  @override
  String get errorNameLength => 'Use 2 to 120 characters.';

  @override
  String get errorPasswordShort => 'Use at least 8 characters.';

  @override
  String get errorPasswordMismatch => 'Passwords don\'t match.';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signUpTitle => 'Create your firm\'s account';

  @override
  String get signUpTrialNote => '14-day free trial. No card needed.';

  @override
  String get tabEmail => 'Email';

  @override
  String get tabMobileOtp => 'Mobile OTP';

  @override
  String get orDivider => 'or';

  @override
  String get fieldEmail => 'Email';

  @override
  String get fieldPassword => 'Password';

  @override
  String get fieldConfirmPassword => 'Confirm password';

  @override
  String get fieldFullName => 'Your name';

  @override
  String get fieldFirmName => 'Firm name';

  @override
  String get fieldMobile => 'Mobile number';

  @override
  String get fieldGstinOptional => 'GSTIN (optional)';

  @override
  String get actionSignIn => 'Sign in';

  @override
  String get actionSendCode => 'Send code';

  @override
  String get actionVerify => 'Verify';

  @override
  String get actionResendCode => 'Resend code';

  @override
  String get actionContinueWithGoogle => 'Continue with Google';

  @override
  String get actionCreateAccount => 'Create an account';

  @override
  String get actionForgotPassword => 'Forgot password?';

  @override
  String get actionHaveAccount => 'Already have an account? Sign in';

  @override
  String get actionCreateFirmAndTrial => 'Create firm & start free trial';

  @override
  String get actionBackToSignIn => 'Back to sign in';

  @override
  String get actionSendResetLink => 'Send reset link';

  @override
  String get otpTitle => 'Enter the code';

  @override
  String otpSentTo(String phone) {
    return 'We sent a 6-digit code to $phone.';
  }

  @override
  String otpResendIn(int seconds) {
    return 'Resend code in ${seconds}s';
  }

  @override
  String get checkEmailTitle => 'Check your email';

  @override
  String get checkEmailBody =>
      'We sent a confirmation link to your email. Open it, then sign in.';

  @override
  String get forgotPasswordTitle => 'Reset your password';

  @override
  String get forgotPasswordBody =>
      'Enter your email and we\'ll send a reset link.';

  @override
  String get resetLinkSent =>
      'If an account exists for that email, a reset link is on its way.';
}
