import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/firm_providers.dart';
import '../../firm/state/session_controller.dart';
import '../../team/state/team_providers.dart';
import '../models/project.dart';
import '../state/projects_providers.dart';
import 'project_labels.dart';

enum _Filter { active, completed, archived, all }

/// The firm's projects the user can see. Card keys: `project.<id>`.
class ProjectsListPage extends ConsumerStatefulWidget {
  const ProjectsListPage({super.key});

  @override
  ConsumerState<ProjectsListPage> createState() => _ProjectsListPageState();
}

class _ProjectsListPageState extends ConsumerState<ProjectsListPage> {
  _Filter _filter = _Filter.active;

  bool _matches(ProjectSummary p) => switch (_filter) {
        _Filter.active => p.status.usesSlot,
        _Filter.completed => p.status == ProjectStatus.completed,
        _Filter.archived => p.status == ProjectStatus.archived,
        _Filter.all => true,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firm = ref.watch(sessionControllerProvider).activeFirm;
    if (firm == null) return const SizedBox.shrink();
    final projects = ref.watch(projectsListProvider(firm.id));
    final canCreate = ref.watch(myPermissionProvider('projects.create')).value ?? false;
    final status = ref.watch(firmStatusSummaryProvider(firm.id)).value;
    final date = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());

    final filterLabels = {
      _Filter.active: l10n.projectsFilterActive,
      _Filter.completed: l10n.projectStatusCompleted,
      _Filter.archived: l10n.projectStatusArchived,
      _Filter.all: l10n.ownerFilterAll,
    };

    return Scaffold(
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              key: const Key('projects.new'),
              onPressed: () => context.go('/projects/new'),
              icon: const Icon(Icons.add),
              label: Text(l10n.projectsNew),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(projectsListProvider(firm.id)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Row(children: [
              Expanded(child: Text(l10n.navProjects, style: Theme.of(context).textTheme.headlineSmall)),
              TextButton.icon(
                key: const Key('projects.templates'),
                onPressed: () => context.go('/projects/templates'),
                icon: const Icon(Icons.copy_all_outlined),
                label: Text(l10n.templatesTitle),
              ),
            ]),
            if (status != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(status.activeProjectLimit == null
                    ? l10n.projectsSeatsUnlimited(status.activeProjects)
                    : l10n.projectsSeats(status.activeProjects, status.activeProjectLimit!)),
              ),
            Wrap(spacing: 8, children: [
              for (final f in _Filter.values)
                ChoiceChip(
                  key: Key('projects.filter.${f.name}'),
                  label: Text(filterLabels[f]!),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
            ]),
            const SizedBox(height: 12),
            if (projects.hasError)
              Text(appErrorMessage(l10n, appErrorFrom(projects.error!)))
            else if (!projects.hasValue)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (projects.value!.where(_matches).isEmpty)
              Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(l10n.projectsEmpty)))
            else
              for (final p in projects.value!.where(_matches))
                Card(
                  key: Key('project.${p.id}'),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.go('/projects/${p.id}?tab=plan'),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            HealthDot(p.health),
                            const SizedBox(width: 8),
                            Expanded(child: Text(p.name, style: Theme.of(context).textTheme.titleMedium)),
                            Text('${p.pctComplete}%'),
                          ]),
                          if (p.clientName != null) Text(p.clientName!, style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(value: p.pctComplete / 100),
                          const SizedBox(height: 8),
                          Text(
                            [
                              projectStatusLabel(l10n, p.status),
                              if (p.targetDate != null) l10n.projectTarget(date.format(p.targetDate!)),
                              if (p.openSnags > 0) l10n.projectOpenSnags(p.openSnags),
                              if (p.openIssues > 0) l10n.projectOpenIssues(p.openIssues),
                            ].join(' · '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
