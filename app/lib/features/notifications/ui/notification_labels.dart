import '../../../l10n/app_localizations.dart';
import '../models/notification.dart';

String alertKindLabel(AppLocalizations l10n, AlertKind k) => switch (k) {
      AlertKind.budgetCrossed => l10n.alertBudgetCrossed,
      AlertKind.offSitePunch => l10n.alertOffSitePunch,
      AlertKind.missedPunchOut => l10n.alertMissedPunchOut,
      AlertKind.lowStock => l10n.alertLowStock,
      AlertKind.overdueSnag => l10n.alertOverdueSnag,
    };
