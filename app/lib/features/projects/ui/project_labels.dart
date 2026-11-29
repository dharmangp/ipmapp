import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../models/activity.dart';
import '../models/project.dart';

const healthColors = {
  Health.green: Color(0xFF1E9E5A),
  Health.amber: Color(0xFFE8A317),
  Health.red: Color(0xFFD93636),
};

String healthLabel(AppLocalizations l10n, Health h) => switch (h) {
      Health.green => l10n.healthGreen,
      Health.amber => l10n.healthAmber,
      Health.red => l10n.healthRed,
    };

class HealthDot extends StatelessWidget {
  const HealthDot(this.health, {super.key, this.size = 12});

  final Health health;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: healthLabel(AppLocalizations.of(context), health),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: healthColors[health], shape: BoxShape.circle),
        ),
      );
}

String projectTypeLabel(AppLocalizations l10n, ProjectType t) => switch (t) {
      ProjectType.residential => l10n.projectTypeResidential,
      ProjectType.commercial => l10n.projectTypeCommercial,
      ProjectType.office => l10n.projectTypeOffice,
      ProjectType.retail => l10n.projectTypeRetail,
      ProjectType.hospitality => l10n.projectTypeHospitality,
    };

String projectStatusLabel(AppLocalizations l10n, ProjectStatus s) => switch (s) {
      ProjectStatus.planning => l10n.projectStatusPlanning,
      ProjectStatus.active => l10n.projectStatusActive,
      ProjectStatus.onHold => l10n.projectStatusOnHold,
      ProjectStatus.completed => l10n.projectStatusCompleted,
      ProjectStatus.archived => l10n.projectStatusArchived,
    };

String activityStatusLabel(AppLocalizations l10n, ActivityStatus s) => switch (s) {
      ActivityStatus.notStarted => l10n.activityNotStarted,
      ActivityStatus.inProgress => l10n.activityInProgress,
      ActivityStatus.onHold => l10n.activityOnHold,
      ActivityStatus.done => l10n.activityDone,
      ActivityStatus.skipped => l10n.activitySkipped,
    };
