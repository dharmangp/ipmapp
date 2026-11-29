import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../projects/models/project.dart';
import '../../team/state/team_providers.dart';
import '../models/stock.dart';
import 'request_list.dart';
import 'stock_tab.dart';

/// A project's requests and site stock, with a shortcut to raise a request for it.
class ProjectMaterialsTab extends ConsumerStatefulWidget {
  const ProjectMaterialsTab({super.key, required this.project});

  final ProjectDetail project;

  @override
  ConsumerState<ProjectMaterialsTab> createState() => _ProjectMaterialsTabState();
}

class _ProjectMaterialsTabState extends ConsumerState<ProjectMaterialsTab> {
  bool _stock = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canRequest = (ref.watch(myPermissionProvider('materials.request')).value ?? false) ||
        (ref.watch(myPermissionProvider('materials.photo_request')).value ?? false);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(l10n.materialsTabRequests)),
              ButtonSegment(value: true, label: Text(l10n.projectSiteStock)),
            ],
            selected: {_stock},
            onSelectionChanged: (s) => setState(() => _stock = s.first),
          ),
          if (canRequest)
            FilledButton.icon(
              key: const Key('project.newRequest'),
              onPressed: () => context.go('/materials/requests/new?project=${widget.project.id}'),
              icon: const Icon(Icons.add),
              label: Text(l10n.requestNewShort),
            ),
        ]),
      ),
      Expanded(
        child: _stock
            ? StockTab(lockedLocation: StockLocation.project(widget.project.id))
            : RequestList(projectId: widget.project.id),
      ),
    ]);
  }
}
