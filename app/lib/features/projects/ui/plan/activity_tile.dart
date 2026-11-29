import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../models/activity.dart';
import '../../models/project.dart';

IconData statusIcon(ActivityStatus s) => switch (s) {
      ActivityStatus.notStarted => Icons.radio_button_unchecked,
      ActivityStatus.inProgress => Icons.timelapse,
      ActivityStatus.onHold => Icons.pause_circle_outline,
      ActivityStatus.done => Icons.check_circle,
      ActivityStatus.skipped => Icons.redo,
    };

/// One plan row. Key: `activity.<id>`.
class ActivityTile extends StatelessWidget {
  const ActivityTile({super.key, required this.project, required this.activity, required this.today, required this.onTap});

  final ProjectDetail project;
  final Activity activity;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final a = activity;
    final fmt = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    final owner = project.memberById(a.ownerId);
    final done = a.status == ActivityStatus.done;
    final skipped = a.status == ActivityStatus.skipped;
    final color = done
        ? const Color(0xFF1E9E5A)
        : a.status == ActivityStatus.inProgress
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: EdgeInsets.only(left: a.parentId == null ? 0 : 32),
      child: ListTile(
        key: Key('activity.${a.id}'),
        onTap: onTap,
        leading: Icon(statusIcon(a.status), color: color),
        title: Text(
          '${a.code}  ${a.name}',
          style: TextStyle(decoration: skipped ? TextDecoration.lineThrough : null),
        ),
        subtitle: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('${fmt.format(a.plannedStart)} – ${fmt.format(a.plannedEnd)}'),
            if (a.status == ActivityStatus.inProgress) Text('${a.progressPct}%'),
            if (owner != null) Text(owner.displayName),
            if (a.isOverdue(today))
              Text(l10n.activityOverdue, style: TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.w600)),
            for (final r in a.rooms)
              Chip(label: Text(r), visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
          ],
        ),
      ),
    );
  }
}
