import '../../../l10n/app_localizations.dart';
import '../models/labour.dart';

String dayTypeLabel(AppLocalizations l10n, AttendanceDayType t) => switch (t) {
      AttendanceDayType.present => l10n.dayPresent,
      AttendanceDayType.half => l10n.dayHalf,
      AttendanceDayType.present15 => l10n.dayPresent15,
      AttendanceDayType.present2 => l10n.dayPresent2,
      AttendanceDayType.presentOt => l10n.dayPresentOt,
      AttendanceDayType.paidLeave => l10n.dayPaidLeave,
      AttendanceDayType.weekOff => l10n.dayWeekOff,
      AttendanceDayType.holiday => l10n.dayHoliday,
      AttendanceDayType.absent => l10n.dayAbsent,
      AttendanceDayType.missedPunchOut => l10n.dayMissedPunchOut,
    };

String payModeLabel(AppLocalizations l10n, PayMode m) => switch (m) {
      PayMode.bank => l10n.payModeBank,
      PayMode.upi => l10n.payModeUpi,
      PayMode.cash => l10n.payModeCash,
      PayMode.cheque => l10n.payModeCheque,
    };

String paymentStatusLabel(AppLocalizations l10n, PaymentStatus s) => switch (s) {
      PaymentStatus.requested => l10n.payStatusRequested,
      PaymentStatus.pending => l10n.payStatusPending,
      PaymentStatus.pendingVerification => l10n.payStatusPendingVerification,
      PaymentStatus.confirmed => l10n.payStatusConfirmed,
      PaymentStatus.rejected => l10n.payStatusRejected,
    };
