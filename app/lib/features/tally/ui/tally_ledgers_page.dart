import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../data/tally_repository.dart';
import '../models/tally.dart';
import '../state/tally_providers.dart';

/// Map IPMAPP parties, cost heads and fixed ledgers to the names used in the firm's Tally. Blank keeps the default.
class TallyLedgersPage extends ConsumerWidget {
  const TallyLedgersPage({super.key});

  String _kindLabel(AppLocalizations l10n, String kind) => switch (kind) {
        'vendor' => l10n.tallyKindVendors,
        'worker' => l10n.tallyKindWorkers,
        'contractor' => l10n.tallyKindContractors,
        'client' => l10n.tallyKindClients,
        'cost_head' => l10n.tallyKindCostHeads,
        _ => l10n.tallyKindFixed,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tallyLedgers)),
      body: asyncBody(
        context,
        ref.watch(tallyLedgersProvider(firmId)),
        (rows) {
          final groups = <String, List<TallyLedger>>{};
          for (final r in rows) {
            groups.putIfAbsent(_kindLabel(l10n, r.kind), () => []).add(r);
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text(l10n.tallyLedgersHelp),
            for (final g in groups.entries) ...[
              Padding(padding: const EdgeInsets.only(top: 16, bottom: 4), child: Text(g.key, style: Theme.of(context).textTheme.titleMedium)),
              for (final r in g.value) _LedgerRow(firmId: firmId, ledger: r),
            ],
          ]);
        },
        onRetry: () => ref.invalidate(tallyLedgersProvider(firmId)),
      ),
    );
  }
}

class _LedgerRow extends ConsumerStatefulWidget {
  const _LedgerRow({required this.firmId, required this.ledger});

  final String firmId;
  final TallyLedger ledger;

  @override
  ConsumerState<_LedgerRow> createState() => _LedgerRowState();
}

class _LedgerRowState extends ConsumerState<_LedgerRow> {
  late final _c = TextEditingController(text: widget.ledger.ledgerName ?? '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final r = widget.ledger;
    final id = '${r.kind}.${r.sourceId ?? r.kind}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Expanded(
          child: TextField(
            key: Key('ledger.$id'),
            controller: _c,
            decoration: InputDecoration(labelText: r.defaultName, hintText: r.defaultName, helperText: r.group, isDense: true),
          ),
        ),
        IconButton(
          key: Key('ledger.save.$id'),
          tooltip: l10n.actionSave,
          icon: const Icon(Icons.check),
          onPressed: () => runMaterialsAction(
            context,
            () => ref.read(tallyRepositoryProvider).setTallyLedger(widget.firmId, r.kind, r.sourceId, _c.text.trim()),
            after: () {
              ref.invalidate(tallyLedgersProvider(widget.firmId));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.tallyLedgerSaved)));
            },
          ),
        ),
      ]),
    );
  }
}
