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
}
