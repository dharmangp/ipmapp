import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../models/project.dart';
import '../../state/projects_providers.dart';
import '../project_form.dart';
import '../project_labels.dart';
import 'tab_helpers.dart';

/// Managers: project status and details. Status chip keys: `settings.status.<db>`.
class ProjectSettingsTab extends ConsumerWidget {
  const ProjectSettingsTab({super.key, required this.project});

  final ProjectDetail project;

  Future<void> _setStatus(BuildContext context, WidgetRef ref, ProjectStatus s) async {
    final l10n = AppLocalizations.of(context);
    if (s == ProjectStatus.completed || s == ProjectStatus.archived) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(l10n.settingsStatusConfirm(projectStatusLabel(l10n, s))),
          content: Text(s == ProjectStatus.archived ? l10n.settingsArchiveBody : l10n.settingsCompleteBody),
          actions: [
            TextButton(key: const Key('settings.cancel'), onPressed: () => Navigator.pop(c, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('settings.confirm'), onPressed: () => Navigator.pop(c, true), child: Text(projectStatusLabel(l10n, s))),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!context.mounted) return;
    await runProjectAction(context, ref, project.id, () => ref.read(projectsRepositoryProvider).setProjectStatus(project.id, s));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.settingsStatus, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final s in ProjectStatus.values)
            ChoiceChip(
              key: Key('settings.status.${s.db}'),
              label: Text(projectStatusLabel(l10n, s)),
              selected: project.status == s,
              onSelected: project.status == s ? null : (_) => _setStatus(context, ref, s),
            ),
        ]),
        const Divider(height: 32),
        Text(l10n.settingsDetails, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ProjectForm(
          key: ValueKey('settings.form.${project.id}'),
          initialName: project.name,
          initial: project.details,
          submitLabel: l10n.actionSave,
          onSubmit: (name, details) async {
            await ref.read(projectsRepositoryProvider).updateProject(project.id, name, details);
            refreshProject(ref, project.id);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.ownerSaved)));
            }
          },
        ),
      ],
    );
  }
}
