import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';

/// Supabase auth errors carry a readable message; everything else goes through the app's error codes.
String authErrorText(AppLocalizations l10n, Object error) {
  if (error is AuthException && !error.runtimeType.toString().contains('RetryableFetch')) {
    return error.message;
  }
  return appErrorMessage(l10n, appErrorFrom(error));
}
