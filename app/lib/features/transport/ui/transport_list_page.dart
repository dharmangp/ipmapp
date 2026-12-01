import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../state/transport_providers.dart';
import 'transport_labels.dart';

/// Transport, machine and tool requests, filtered: mine, to approve, open, all.
class TransportListPage extends ConsumerStatefulWidget {
  const TransportListPage({super.key, this.filter});

  final String? filter;

  @override
  ConsumerState<TransportListPage> createState() => _TransportListPageState();
}

class _TransportListPageState extends ConsumerState<TransportListPage> {
  static const filters = ['mine', 'to_approve', 'open', 'all'];
  late String _filter = filters.contains(widget.filter) ? widget.filter! : 'open';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    final labels = {
      'mine': l10n.transportFilterMine,
      'to_approve': l10n.transportFilterToApprove,
      'open': l10n.transportFilterOpen,
      'all': l10n.transportFilterAll,
    };
    final day = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    return Scaffold(
      appBar: AppBar(title: Text(l10n.transportTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('transport.new'),
        onPressed: () => context.go('/transport/new'),
        icon: const Icon(Icons.add),
        label: Text(l10n.transportNew),
      ),
      body: firmId == null
          ? const SizedBox.shrink()
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Wrap(spacing: 8, children: [
                  for (final f in filters)
                    ChoiceChip(
                      key: Key('transport.filter.$f'),
                      label: Text(labels[f]!),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                ]),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => ref.invalidate(transportListProvider((firmId, _filter))),
                  child: asyncBody(
                    context,
                    ref.watch(transportListProvider((firmId, _filter))),
                    (rows) => rows.isEmpty
                        ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(l10n.transportNone))])
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 88),
                            itemCount: rows.length,
                            itemBuilder: (_, i) {
                              final r = rows[i];
                              return ListTile(
                                key: Key('transport.row.${r.id}'),
                                title: Text([r.numberLabel, transportKindLabel(l10n, r.kind), r.title].join(' · ')),
                                subtitle: Text([r.projectName, l10n.transportNeededOn(day.format(r.neededOn))].join(' · ')),
                                trailing: Chip(label: Text(transportStatusLabel(l10n, r.status))),
                                onTap: () => context.go('/transport/${r.id}'),
                              );
                            },
                          ),
                    onRetry: () => ref.invalidate(transportListProvider((firmId, _filter))),
                  ),
                ),
              ),
            ]),
    );
  }
}
