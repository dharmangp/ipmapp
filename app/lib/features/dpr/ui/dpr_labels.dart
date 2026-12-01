import '../../../l10n/app_localizations.dart';
import '../../labour/models/labour.dart' show AttendanceDayType;
import '../../labour/ui/labour_labels.dart' show dayTypeLabel;
import '../../projects/models/activity.dart' show ActivityStatus;
import '../../projects/models/project_items.dart' show IssueStatus;
import '../../projects/ui/project_labels.dart' show activityStatusLabel;
import '../../projects/ui/tabs/issues_tab.dart' show issueStatusLabel;
import '../models/dpr.dart';

/// A database day type as its label; unknown values come through as they are.
String dayTypeText(AppLocalizations l10n, String db) {
  final t = AttendanceDayType.values.where((e) => e.db == db).firstOrNull;
  return t == null ? db : dayTypeLabel(l10n, t);
}

String activityStatusText(AppLocalizations l10n, String db) {
  final s = ActivityStatus.values.where((e) => e.db == db).firstOrNull;
  return s == null ? db : activityStatusLabel(l10n, s);
}

String issueStatusText(AppLocalizations l10n, String db) {
  final s = IssueStatus.values.where((e) => e.db == db).firstOrNull;
  return s == null ? db : issueStatusLabel(l10n, s);
}

/// worker | contractor | chowk.
String planKindText(AppLocalizations l10n, String kind) => switch (kind) {
      'contractor' => l10n.dprKindContractor,
      'chowk' => l10n.dprKindChowk,
      _ => l10n.dprKindWorker,
    };

String dprStatusLabel(AppLocalizations l10n, DprStatus s) => switch (s) {
      DprStatus.draft => l10n.dprStatusDraft,
      DprStatus.submitted => l10n.dprStatusSubmitted,
    };
