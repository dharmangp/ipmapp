import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../logic/ledger_export.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'money_labels.dart';

/// First day of the Indian financial year that [d] falls in.
DateTime fyStart(DateTime d) => DateTime(d.month >= 4 ? d.year : d.year - 1, 4, 1);

/// A party's ledger for a date range (default: this financial year), with a running balance and PDF / Excel.
/// [kind]: vendor | worker | contractor | client (id = project) | project.
class LedgerPage extends ConsumerStatefulWidget {
  const LedgerPage({super.key, required this.kind, required this.id, this.name});

  final String kind;
  final String id;
  final String? name;

  @override
  ConsumerState<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends ConsumerState<LedgerPage> {
  late DateTime _to = DateUtils.dateOnly(DateTime.now());
  late DateTime _from = fyStart(_to);

  Future<void> _export(String title, List<LedgerRow> rows, bool excel) async {
    final l10n = AppLocalizations.of(context);
    await runMaterialsAction(context, () async {
      final pickers = ref.read(pickersProvider);
      return excel
          ? pickers.saveFile('$title.xlsx', ledgerXlsx(l10n, title, rows),
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
          : pickers.saveFile('$title.pdf', await ledgerExportPdf(l10n, title, rows), 'application/pdf');
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final title = l10n.ledgerTitle(widget.name ?? widget.kind);
    final rows = ref.watch(ledgerProvider((firmId, widget.kind, widget.id, _from, _to)));

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          TextButton.icon(
            key: const Key('ledger.from'),
            icon: const Icon(Icons.event_outlined),
            label: Text('${l10n.ledgerFrom}: ${shortDate(context, _from)}'),
            onPressed: () async {
              final d = await pickDate(context, _from, last: _to);
              if (d != null) setState(() => _from = d);
            },
          ),
          TextButton.icon(
            key: const Key('ledger.to'),
            icon: const Icon(Icons.event_outlined),
            label: Text('${l10n.ledgerTo}: ${shortDate(context, _to)}'),
            onPressed: () async {
              final d = await pickDate(context, _to, first: _from);
              if (d != null) setState(() => _to = d);
            },
          ),
          OutlinedButton(
            key: const Key('ledger.pdf'),
            onPressed: rows.hasValue ? () => _export(title, rows.value!, false) : null,
            child: Text(l10n.ledgerPdf),
          ),
          OutlinedButton(
            key: const Key('ledger.xlsx'),
            onPressed: rows.hasValue ? () => _export(title, rows.value!, true) : null,
            child: Text(l10n.ledgerExcel),
          ),
        ]),
        const SizedBox(height: 8),
        asyncBody(context, rows, (list) {
          if (list.length <= 1 && list.every((r) => r.debitPaise == 0 && r.creditPaise == 0)) {
            return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.ledgerEmpty));
          }
          final balance = runningBalance(list);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(columns: [
              DataColumn(label: Text(l10n.ledgerColDate)),
              DataColumn(label: Text(l10n.ledgerColRef)),
              DataColumn(label: Text(l10n.ledgerColDescription)),
              DataColumn(label: Text(l10n.ledgerColDebit), numeric: true),
              DataColumn(label: Text(l10n.ledgerColCredit), numeric: true),
              DataColumn(label: Text(l10n.ledgerColBalance), numeric: true),
            ], rows: [
              for (final (i, r) in list.indexed)
                DataRow(cells: [
                  DataCell(Text(shortDate(context, r.onDate))),
                  DataCell(Text(r.ref ?? '')),
                  DataCell(Text(r.description)),
                  DataCell(Text(r.debitPaise == 0 ? '' : formatInr(r.debitPaise))),
                  DataCell(Text(r.creditPaise == 0 ? '' : formatInr(r.creditPaise))),
                  DataCell(Text(formatInr(balance[i]))),
                ]),
            ]),
          );
        }, onRetry: () => ref.invalidate(ledgerProvider)),
      ]),
    );
  }
}
