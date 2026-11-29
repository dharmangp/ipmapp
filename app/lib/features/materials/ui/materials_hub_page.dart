import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../team/state/team_providers.dart';
import '../data/materials_repository.dart';
import 'catalogue_tab.dart';
import 'request_list.dart';
import 'stock_tab.dart';
import 'stores_vendors_tab.dart';

/// Tabs of the materials hub.
enum MaterialsTab { requests, approvals, stock, catalogue, suppliers }

/// Requests, approvals, stock, the catalogue, and stores & vendors in one place. `?tab=<name>` picks the tab.
class MaterialsHubPage extends ConsumerWidget {
  const MaterialsHubPage({super.key, this.tab = MaterialsTab.requests});

  final MaterialsTab tab;

  static MaterialsTab tabFrom(String? name) =>
      MaterialsTab.values.firstWhere((t) => t.name == name, orElse: () => MaterialsTab.requests);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final canApprove = ref.watch(myPermissionProvider('approvals.approve')).value ?? false;
    final canRequest = (ref.watch(myPermissionProvider('materials.request')).value ?? false) ||
        (ref.watch(myPermissionProvider('materials.photo_request')).value ?? false);
    final tabs = [
      MaterialsTab.requests,
      if (canApprove) MaterialsTab.approvals,
      MaterialsTab.stock,
      MaterialsTab.catalogue,
      MaterialsTab.suppliers,
    ];
    final index = tabs.indexOf(tab).clamp(0, tabs.length - 1);
    String label(MaterialsTab t) => switch (t) {
          MaterialsTab.requests => l10n.materialsTabRequests,
          MaterialsTab.approvals => l10n.materialsTabApprovals,
          MaterialsTab.stock => l10n.materialsTabStock,
          MaterialsTab.catalogue => l10n.materialsTabCatalogue,
          MaterialsTab.suppliers => l10n.materialsTabSuppliers,
        };
    Widget body(MaterialsTab t) => switch (t) {
          MaterialsTab.requests => const RequestList(),
          MaterialsTab.approvals => const RequestList(initialFilter: RequestFilter.toApprove, showChips: false),
          MaterialsTab.stock => const StockTab(),
          MaterialsTab.catalogue => const CatalogueTab(),
          MaterialsTab.suppliers => const StoresVendorsTab(),
        };

    return DefaultTabController(
      key: ValueKey('materials.${tabs.length}.${tabs[index].name}'),
      length: tabs.length,
      initialIndex: index,
      child: Scaffold(
        floatingActionButton: canRequest && tabs[index] == MaterialsTab.requests
            ? FloatingActionButton.extended(
                key: const Key('materials.new'),
                onPressed: () => context.go('/materials/requests/new'),
                icon: const Icon(Icons.add),
                label: Text(l10n.requestNewShort),
              )
            : null,
        body: Column(children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            onTap: (i) => context.go('/materials?tab=${tabs[i].name}'),
            tabs: [for (final t in tabs) Tab(text: label(t))],
          ),
          Expanded(child: TabBarView(physics: const NeverScrollableScrollPhysics(), children: [for (final t in tabs) body(t)])),
        ]),
      ),
    );
  }
}
