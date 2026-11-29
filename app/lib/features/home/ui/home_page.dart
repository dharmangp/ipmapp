import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/brand_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/firm_providers.dart';
import '../../firm/state/session_controller.dart';
import '../../firm/ui/firm_status_banner.dart';
import '../../firm/ui/role_labels.dart';
import '../../projects/state/projects_providers.dart';
import '../../projects/ui/project_labels.dart';

/// Stage 1 home: firm status, and shortcuts to Team and the owner console.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    final firm = session.activeFirm;
    if (firm == null) return const SizedBox.shrink();
    final status = ref.watch(firmStatusSummaryProvider(firm.id));
    final projects = ([...?ref.watch(projectsListProvider(firm.id)).value?.where((p) => p.status.usesSlot)]
          ..sort((a, b) => b.health.index.compareTo(a.health.index)))
        .take(3)
        .toList();
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (status.value case final s?) ...[FirmStatusBanner(summary: s), const SizedBox(height: 16)],
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: BrandColors.brandGradient, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.homeWelcome(firm.name),
                  style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(rolesLabel(l10n, firm.roles), style: const TextStyle(color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Tile(
              key: const Key('home.projects'),
              icon: Icons.architecture_outlined,
              title: l10n.navProjects,
              body: l10n.homeProjectsTileBody,
              onTap: () => context.go('/projects'),
            ),
            _Tile(
              key: const Key('home.team'),
              icon: Icons.group_outlined,
              title: l10n.navTeam,
              body: l10n.homeTeamTileBody,
              onTap: () => context.go('/team'),
            ),
            if (session.isPlatformAdmin)
              _Tile(
                key: const Key('home.owner'),
                icon: Icons.admin_panel_settings_outlined,
                title: l10n.navOwnerConsole,
                body: l10n.homeOwnerTileBody,
                onTap: () => context.go('/owner'),
              ),
          ],
        ),
        // The three projects that most need attention (red first).
        if (projects.isNotEmpty) ...[
          const SizedBox(height: 16),
          for (final p in projects)
            Card(
              child: ListTile(
                key: Key('home.project.${p.id}'),
                leading: HealthDot(p.health),
                title: Text(p.name),
                subtitle: LinearProgressIndicator(value: p.pctComplete / 100),
                trailing: Text('${p.pctComplete}%'),
                onTap: () => context.go('/projects/${p.id}?tab=plan'),
              ),
            ),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.icon, required this.title, required this.body, required this.onTap});

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, size: 32, color: BrandColors.blue),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.titleMedium),
                      Text(body, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
