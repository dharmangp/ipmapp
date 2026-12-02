import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../models/project.dart';
import '../state/projects_providers.dart';
import 'plan/plan_tab.dart';
import 'project_labels.dart';
import 'tabs/project_tabs.dart';

/// Tabs on the project page, in order. `settings` is shown only to managers.
enum ProjectTab { plan, materials, ffe, approvals, boq, snags, issues, variations, money, gallery, files, comments, team, settings }

class ProjectDetailPage extends ConsumerWidget {
  const ProjectDetailPage({super.key, required this.projectId, this.tab = ProjectTab.plan});

  final String projectId;
  final ProjectTab tab;

  static ProjectTab tabFrom(String? name) => ProjectTab.values.where((t) => t.name == name).firstOrNull ?? ProjectTab.plan;

  String _label(AppLocalizations l10n, ProjectTab t) => switch (t) {
        ProjectTab.plan => l10n.tabPlan,
      ProjectTab.materials => l10n.navMaterials,
      ProjectTab.ffe => l10n.tabFfe,
        ProjectTab.approvals => l10n.tabApprovals,
        ProjectTab.boq => l10n.tabBoq,
        ProjectTab.snags => l10n.tabSnags,
        ProjectTab.issues => l10n.tabIssues,
        ProjectTab.variations => l10n.tabVariations,
        ProjectTab.money => l10n.tabMoney,
        ProjectTab.gallery => l10n.tabGallery,
        ProjectTab.files => l10n.tabFiles,
        ProjectTab.comments => l10n.tabComments,
        ProjectTab.team => l10n.tabTeam,
        ProjectTab.settings => l10n.tabSettings,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(projectDetailProvider(projectId));
    if (detail.hasError) return Center(child: Text(appErrorMessage(l10n, appErrorFrom(detail.error!))));
    final p = detail.value;
    if (p == null) return const Center(child: CircularProgressIndicator());

    final tabs = [
      for (final t in ProjectTab.values)
        if ((t != ProjectTab.settings || p.canManage) &&
            ((t != ProjectTab.variations && t != ProjectTab.money) || p.canViewMoney))
          t,
    ];
    final index = tabs.indexOf(tab).clamp(0, tabs.length - 1);
    void go(ProjectTab t) => context.go('/projects/$projectId?tab=${t.name}');

    return DefaultTabController(
      // Keyed on the selected tab so a URL change (deep link, back button) re-selects the right tab.
      key: ValueKey('tabs.$projectId.${tabs.length}.${tabs[index].name}'),
      length: tabs.length,
      initialIndex: index,
      child: Column(
        children: [
          _Header(project: p),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            onTap: (i) => go(tabs[i]),
            tabs: [for (final t in tabs) Tab(key: Key('tab.${t.name}'), text: _label(l10n, t))],
          ),
          const Divider(height: 1),
          Expanded(
            child: switch (tabs[index]) {
              ProjectTab.plan => PlanTab(project: p, onOpenSnags: () => go(ProjectTab.snags)),
              final t => projectTabBody(t.name, p),
            },
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.project});

  final ProjectDetail project;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = project;
    final date = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            HealthDot(p.health, size: 14),
            const SizedBox(width: 8),
            Expanded(child: Text(p.name, style: Theme.of(context).textTheme.titleLarge)),
            Chip(label: Text(projectStatusLabel(l10n, p.status)), visualDensity: VisualDensity.compact),
          ]),
          Text(
            [
              if (p.clientName != null) p.clientName!,
              l10n.projectStarts(date.format(p.startDate)),
              if (p.targetDate != null) l10n.projectTarget(date.format(p.targetDate!)),
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: LinearProgressIndicator(key: const Key('project.progress'), value: p.pctComplete / 100)),
            const SizedBox(width: 8),
            Text('${p.pctComplete}%'),
          ]),
        ],
      ),
    );
  }
}
