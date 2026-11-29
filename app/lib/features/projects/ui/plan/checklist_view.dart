import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/clock.dart';
import '../../../../l10n/app_localizations.dart';
import '../../models/activity.dart';
import '../../models/project.dart';
import '../../state/projects_providers.dart';
import 'activity_tile.dart';
import 'progress_sheet.dart';

/// The plan as a phone-friendly checklist, grouped by phase.
class ChecklistView extends ConsumerWidget {
  const ChecklistView({super.key, required this.project, this.onOpenSnags, this.onEditActivity, this.header});

  final ProjectDetail project;

  /// Called from the walkthrough activity (27) to jump to the snag list.
  final VoidCallback? onOpenSnags;

  /// When set (manager edit mode), tapping an activity edits it instead of logging progress.
  final void Function(Activity activity)? onEditActivity;

  /// Optional widgets shown above the phases (edit-mode toolbar).
  final Widget? header;

  Future<void> _openProgress(BuildContext context, WidgetRef ref, Activity a) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(child: SingleChildScrollView(child: ProgressSheet(project: project, activity: a))),
    );
    if (saved == true) refreshProject(ref, project.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(clockProvider)();

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        ?header,
        for (final phase in project.phases)
          Builder(builder: (context) {
            final top = phase.topLevel;
            final closed = top.where((a) => a.isClosed).length;
            return ExpansionTile(
              key: PageStorageKey('phase.${phase.id}'),
              initiallyExpanded: top.isEmpty || closed < top.length,
              title: Text('${l10n.phaseLabel(phase.position)}  ${phase.name}'),
              trailing: Text('$closed/${top.length}'),
              children: [
                for (final a in phase.activities)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ActivityTile(
                        project: project,
                        activity: a,
                        today: today,
                        onTap: onEditActivity != null ? () => onEditActivity!(a) : () => _openProgress(context, ref, a),
                      ),
                      if (a.kind == ActivityKind.snagWalkthrough && onOpenSnags != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 56, bottom: 8),
                            child: TextButton.icon(
                              key: const Key('activity.openSnags'),
                              onPressed: onOpenSnags,
                              icon: const Icon(Icons.checklist),
                              label: Text(l10n.openSnagList),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            );
          }),
      ],
    );
  }
}
