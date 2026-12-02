import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/app_localizations.dart';

/// Errors the app knows how to explain. Server RPCs raise the snake_case codes.
enum AppErrorCode {
  notAuthorized('not_authorized'),
  firmReadOnly('firm_read_only'),
  coreSeatLimitReached('core_seat_limit_reached'),
  lastAdmin('last_admin'),
  invalidGstin('invalid_gstin'),
  invalidPhone('invalid_phone'),
  invalidInput('invalid_input'),
  projectLimitReached('project_limit_reached'),
  dependencyCycle('dependency_cycle'),
  openSnags('open_snags'),
  invalidDates('invalid_dates'),
  insufficientStock('insufficient_stock'),
  invalidState('invalid_state'),
  periodSettled('period_settled'),
  advanceLimit('advance_limit'),
  alreadyPunchedIn('already_punched_in'),
  notPunchedIn('not_punched_in'),
  invalidTime('invalid_time'),
  firmProfileIncomplete('firm_profile_incomplete'),
  invoiceLocked('invoice_locked'),
  overAllocated('over_allocated'),
  duplicateBill('duplicate_bill'),
  alreadySubmitted('already_submitted'),
  duplicateLead('duplicate_lead'),
  approvalsPending('approvals_pending'),
  signoffPending('signoff_pending'),
  approvalLocked('approval_locked'),
  overBilled('over_billed'),
  aiLimitReached('ai_limit_reached'),
  aiFailed('ai_failed'),
  network(null),
  unknown(null);

  const AppErrorCode(this.serverCode);

  /// The code the database raises, or null for client-side categories.
  final String? serverCode;
}

/// Thrown by repositories so the UI can show a specific message.
class AppException implements Exception {
  const AppException(this.code, [this.cause]);

  final AppErrorCode code;
  final Object? cause;

  @override
  String toString() => 'AppException(${code.name})';
}

/// The app error for a server code such as `ai_limit_reached`; [AppErrorCode.unknown] when it isn't one we explain.
AppErrorCode appErrorFromServerCode(String? code) => code == 'bad_input'
    ? AppErrorCode.invalidInput
    : AppErrorCode.values.firstWhere((c) => c.serverCode != null && c.serverCode == code, orElse: () => AppErrorCode.unknown);

AppErrorCode appErrorFrom(Object error) {
  if (error is AppException) return error.code;
  if (error is PostgrestException) {
    for (final code in AppErrorCode.values) {
      if (code.serverCode != null && code.serverCode == error.message) return code;
    }
    return AppErrorCode.unknown;
  }
  if (error is AuthRetryableFetchException) return AppErrorCode.network;
  // dart:io's SocketException and package:http's ClientException, matched by name
  // so this file also compiles for the web.
  final type = error.runtimeType.toString();
  if (type.contains('SocketException') || type.contains('ClientException')) {
    return AppErrorCode.network;
  }
  return AppErrorCode.unknown;
}

String appErrorMessage(AppLocalizations l10n, AppErrorCode code) => switch (code) {
      AppErrorCode.notAuthorized => l10n.errorNotAuthorized,
      AppErrorCode.firmReadOnly => l10n.errorFirmReadOnly,
      AppErrorCode.coreSeatLimitReached => l10n.errorCoreSeatLimitReached,
      AppErrorCode.lastAdmin => l10n.errorLastAdmin,
      AppErrorCode.invalidGstin => l10n.errorInvalidGstin,
      AppErrorCode.invalidPhone => l10n.errorInvalidPhone,
      AppErrorCode.invalidInput => l10n.errorInvalidInput,
      AppErrorCode.projectLimitReached => l10n.errorProjectLimitReached,
      AppErrorCode.dependencyCycle => l10n.errorDependencyCycle,
      AppErrorCode.openSnags => l10n.errorOpenSnags,
      AppErrorCode.invalidDates => l10n.errorInvalidDates,
      AppErrorCode.insufficientStock => l10n.errorInsufficientStock,
      AppErrorCode.invalidState => l10n.errorInvalidState,
      AppErrorCode.periodSettled => l10n.errorPeriodSettled,
      AppErrorCode.advanceLimit => l10n.errorAdvanceLimit,
      AppErrorCode.alreadyPunchedIn => l10n.errorAlreadyPunchedIn,
      AppErrorCode.notPunchedIn => l10n.errorNotPunchedIn,
      AppErrorCode.invalidTime => l10n.errorInvalidTime,
      AppErrorCode.firmProfileIncomplete => l10n.errorFirmProfileIncomplete,
      AppErrorCode.invoiceLocked => l10n.errorInvoiceLocked,
      AppErrorCode.overAllocated => l10n.errorOverAllocated,
      AppErrorCode.duplicateBill => l10n.errorDuplicateBill,
      AppErrorCode.alreadySubmitted => l10n.errorAlreadySubmitted,
      AppErrorCode.duplicateLead => l10n.errorDuplicateLead,
      AppErrorCode.approvalsPending => l10n.errorApprovalsPending,
      AppErrorCode.signoffPending => l10n.errorSignoffPending,
      AppErrorCode.approvalLocked => l10n.errorApprovalLocked,
      AppErrorCode.overBilled => l10n.errorOverBilled,
      AppErrorCode.aiLimitReached => l10n.errorAiLimitReached,
      AppErrorCode.aiFailed => l10n.errorAiFailed,
      AppErrorCode.network => l10n.errorNetwork,
      AppErrorCode.unknown => l10n.errorUnknown,
    };
