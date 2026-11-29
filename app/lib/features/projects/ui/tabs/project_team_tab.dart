import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../firm/ui/role_labels.dart';
import '../../../team/state/team_providers.dart';
import '../../data/projects_repository.dart';
import '../../models/project.dart';
import 'tab_helpers.dart';

/// Who is on the project. Managers add or remove firm members. Add keys: `team.add.<userId>`.
class ProjectTeamTab extends ConsumerWidget {
  const ProjectTeamTab({super.key, required this.project});

  final ProjectDetail project;

  Future<void> _set(BuildContext context, WidgetRef ref, List<String> ids) =>
      runProjectAction(context, ref, project.id, () => ref.read(projectsRepositoryProvider).setProjectMembers(project.id, ids));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current = [for (final m in project.members) m.userId];
    final firmMembers = project.canManage ? ref.watch(membersProvider(project.firmId)).value ?? const [] : const [];
    final addable = [for (final m in firmMembers) if (!current.contains(m.userId)) m];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.projectTeamTitle, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final m in project.members)
          Card(
            child: ListTile(
              key: Key('team.member.${m.userId}'),
              leading: const Icon(Icons.person_outline),
              title: Text(m.displayName),
              subtitle: Text(rolesLabel(l10n, m.roles)),
              trailing: project.canManage
                  ? IconButton(
                      key: Key('team.remove.${m.userId}'),
                      tooltip: l10n.projectTeamRemove,
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () => _set(context, ref, [for (final id in current) if (id != m.userId) id]),
                    )
                  : null,
            ),
          ),
        if (project.canManage && addable.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l10n.projectTeamAdd, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final m in addable)
            ListTile(
              key: Key('team.add.${m.userId}'),
              leading: const Icon(Icons.person_add_alt_1_outlined),
              title: Text(m.displayName),
              subtitle: Text(rolesLabel(l10n, m.roles)),
              onTap: () => _set(context, ref, [...current, m.userId]),
            ),
        ],
      ],
    );
  }
}
