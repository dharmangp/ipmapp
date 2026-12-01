import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../state/portal_providers.dart';

/// The client's Home: one card per project (any firm), with progress, the next activity and pending approvals.
class PortalHome extends ConsumerWidget {
  const PortalHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final day = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(portalProjectsProvider),
      child: asyncBody(
        context,
        ref.watch(portalProjectsProvider),
        (rows) => ListView(padding: const EdgeInsets.all(16), children: [
          Text(l10n.portalWelcome, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          if (rows.isEmpty) Text(l10n.portalNoProjects),
          for (final p in rows)
            Card(
              child: InkWell(
                key: Key('portal.card.${p.id}'),
                onTap: () => context.go('/portal/${p.id}'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p.name} · ${p.pct} %', style: theme.textTheme.titleMedium),
                    Text(p.firmName, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: p.pct / 100),
                    const SizedBox(height: 8),
                    if (p.nextActivity != null)
                      Text(p.nextActivityStart == null
                          ? l10n.portalNext(p.nextActivity!)
                          : l10n.portalNextOn(p.nextActivity!, day.format(p.nextActivityStart!))),
                    if (p.pendingApprovals > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Chip(
                          avatar: const Icon(Icons.how_to_vote_outlined, size: 18),
                          label: Text(l10n.portalPendingApprovals(p.pendingApprovals)),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
        ]),
        onRetry: () => ref.invalidate(portalProjectsProvider),
      ),
    );
  }
}
