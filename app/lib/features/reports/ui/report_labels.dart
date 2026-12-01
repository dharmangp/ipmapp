import '../../../l10n/app_localizations.dart';
import '../models/report.dart';

String reportKindLabel(AppLocalizations l10n, ReportKind k) => switch (k) {
      ReportKind.projectSummary => l10n.reportKindProjectSummary,
      ReportKind.spend => l10n.reportKindSpend,
      ReportKind.payments => l10n.reportKindPayments,
      ReportKind.attendance => l10n.reportKindAttendance,
      ReportKind.dpr => l10n.reportKindDpr,
    };

String reportFrequencyLabel(AppLocalizations l10n, ReportFrequency f) => switch (f) {
      ReportFrequency.daily => l10n.reportFreqDaily,
      ReportFrequency.weekly => l10n.reportFreqWeekly,
      ReportFrequency.monthly => l10n.reportFreqMonthly,
    };

/// DPR runs daily; the others weekly or monthly (the server rule).
List<ReportFrequency> frequenciesFor(ReportKind k) =>
    k == ReportKind.dpr ? const [ReportFrequency.daily] : const [ReportFrequency.weekly, ReportFrequency.monthly];
