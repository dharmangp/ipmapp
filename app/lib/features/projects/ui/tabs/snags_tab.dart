import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/clock.dart';
import '../../../../core/errors/app_error.dart';
import '../../../../core/widgets/date_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../logic/pickers.dart';
import '../../models/activity.dart';
import '../../models/project.dart';
import '../../models/project_items.dart';
import '../../state/projects_providers.dart';
import 'tab_helpers.dart';

/// Snag list from the client walkthrough (activity kind snag_walkthrough). Checkbox keys: `snag.check.<id>`.
class SnagsTab extends ConsumerWidget {
  const SnagsTab({super.key, required this.project});

  final ProjectDetail project;

  Activity? get _walkthrough =>
      project.allActivities.where((a) => a.kind == ActivityKind.snagWalkthrough).firstOrNull;

  Future<void> _add(BuildContext context, WidgetRef ref, Activity walkthrough) async {
    final l10n = AppLocalizations.of(context);
    final title = TextEditingController();
    final room = TextEditingController();
    String? owner;
    DateTime? due;
    var photos = <PickedFile>[];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(l10n.snagAdd),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(key: const Key('snag.title'), controller: title, decoration: InputDecoration(labelText: l10n.snagTitle)),
              TextField(key: const Key('snag.room'), controller: room, decoration: InputDecoration(labelText: l10n.snagRoom)),
              memberDropdown(c, project, owner, (v) => set(() => owner = v), label: l10n.activityOwner, key: const Key('snag.owner')),
              DateField(key: const Key('snag.due'), label: l10n.snagDue, value: due, onChanged: (d) => set(() => due = d)),
              const SizedBox(height: 8),
              PhotoPickerRow(photos: photos, onChanged: (p) => set(() => photos = p)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('snag.save'), onPressed: () => Navigator.pop(c, true), child: Text(l10n.actionSave)),
          ],
        ),
      ),
    );
    if (ok != true || title.text.trim().isEmpty || !context.mounted) return;
    await runProjectAction(context, ref, project.id, () async {
      final id = await ref.read(projectsRepositoryProvider).createSnag(walkthrough.id, title.text.trim(),
          room: room.text.trim().isEmpty ? null : room.text.trim(), ownerId: owner, dueDate: due);
      await uploadPhotos(ref, project, photos, {'snag_id': id});
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final snags = ref.watch(snagsProvider(project.id));
    final today = ref.watch(clockProvider)();
    final walkthrough = _walkthrough;
    final fmt = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());

    if (snags.hasError) return Center(child: Text(appErrorMessage(l10n, appErrorFrom(snags.error!))));
    if (!snags.hasValue) return const Center(child: CircularProgressIndicator());
    final list = [...snags.value!]..sort((a, b) => a.status.index.compareTo(b.status.index));
    final open = list.where((s) => s.status == SnagStatus.open).length;

    return Scaffold(
      floatingActionButton: walkthrough == null
          ? null
          : FloatingActionButton.extended(
              key: const Key('snags.add'),
              onPressed: () => _add(context, ref, walkthrough),
              icon: const Icon(Icons.add),
              label: Text(l10n.snagAdd),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          if (walkthrough == null) Text(l10n.snagNoWalkthrough),
          if (open > 0)
            MaterialBanner(
              key: const Key('snags.banner'),
              content: Text(l10n.snagsOpenBanner(open)),
              leading: const Icon(Icons.warning_amber_rounded),
              actions: const [SizedBox.shrink()],
            ),
          if (list.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(l10n.snagsEmpty))),
          for (final s in list)
            Card(
              child: CheckboxListTile(
                key: Key('snag.check.${s.id}'),
                value: s.status == SnagStatus.closed,
                onChanged: (v) => runProjectAction(context, ref, project.id,
                    () => ref.read(projectsRepositoryProvider).setSnagStatus(s.id, v == true ? SnagStatus.closed : SnagStatus.open)),
                title: Text(s.title,
                    style: TextStyle(decoration: s.status == SnagStatus.closed ? TextDecoration.lineThrough : null)),
                subtitle: Text([
                  if (s.room != null) s.room!,
                  if (project.memberById(s.ownerId) case final m?) m.displayName,
                  if (s.dueDate != null) l10n.snagDueOn(fmt.format(s.dueDate!)),
                  if (s.isOverdue(today)) l10n.activityOverdue,
                ].join(' · ')),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ),
        ],
      ),
    );
  }
}
