import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../data/tally_repository.dart';
import '../logic/day_book.dart';
import '../logic/tally_xml.dart';
import '../models/tally.dart';
import '../state/tally_providers.dart';

/// Export vouchers to TallyPrime XML (logged, so nothing goes twice) and the Excel day book.
class TallyPage extends ConsumerStatefulWidget {
  const TallyPage({super.key});

  @override
  ConsumerState<TallyPage> createState() => _TallyPageState();
}

class _TallyPageState extends ConsumerState<TallyPage> {
  TallyVoucherType _type = TallyVoucherType.purchase;
  late DateTime _from = () {
    final n = DateTime.now();
    return DateTime(n.year, n.month - 1);
  }();
  late DateTime _to = DateTime(_from.year, _from.month + 1, 0);
  bool _includeExported = false;

  String _label(AppLocalizations l10n, TallyVoucherType t) => switch (t) {
        TallyVoucherType.sales => l10n.tallySales,
        TallyVoucherType.purchase => l10n.tallyPurchase,
        TallyVoucherType.payment => l10n.tallyPayment,
        TallyVoucherType.receipt => l10n.tallyReceipt,
        TallyVoucherType.journal => l10n.tallyJournal,
      };

  Future<void> _pickDates() async {
    final r = await showDateRangePicker(
        context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDateRange: DateTimeRange(start: _from, end: _to));
    if (r != null) {
      setState(() {
        _from = r.start;
        _to = r.end;
      });
    }
  }

  Future<void> _export(String firmId, TallyData d) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final pickers = ref.read(pickersProvider);
    final repo = ref.read(tallyRepositoryProvider);
    final r = await runMaterialsAction(context, () async {
      final saved = await pickers.saveFile('tally-${_type.db}-${dbDay(_from)}-${dbDay(_to)}.xml',
          Uint8List.fromList(utf8.encode(tallyXml(d, _type))), 'application/xml');
      if (!saved) return null;
      return repo.recordTallyExport(firmId, _type, _from, _to, [
        for (final v in d.vouchers) {'source_table': v.sourceTable, 'source_id': v.sourceId},
      ]);
    }, after: () {
      ref.invalidate(tallyVouchersProvider);
      ref.invalidate(tallyExportsProvider);
    });
    if (r != null) messenger.showSnackBar(SnackBar(content: Text(l10n.tallyExported(r.logged, r.skipped))));
  }

  Future<void> _dayBook(String firmId) async {
    final pickers = ref.read(pickersProvider);
    final repo = ref.read(tallyRepositoryProvider);
    await runMaterialsAction(context, () async {
      final all = [
        for (final t in TallyVoucherType.values) await repo.tallyVouchers(firmId, t, _from, _to, true),
      ];
      final merged = TallyData(
        company: all.first.company,
        vouchers: [for (final d in all) ...d.vouchers]..sort((a, b) => a.date.compareTo(b.date)),
        ledgers: const [],
        unmapped: const [],
      );
      await pickers.saveFile('daybook-${dbDay(_from)}-${dbDay(_to)}.xlsx', dayBookXlsx(merged, 'Day book'),
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final fmt = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    final key = (firmId, _type, _from, _to, _includeExported);
    final value = ref.watch(tallyVouchersProvider(key));
    final d = value.value;
    final logs = ref.watch(tallyExportsProvider(firmId)).value ?? const <TallyExportLog>[];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tallyTitle), actions: [
        TextButton.icon(
          key: const Key('tally.ledgers'),
          onPressed: () => context.go('/money/tally/ledgers'),
          icon: const Icon(Icons.account_tree_outlined),
          label: Text(l10n.tallyLedgers),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in TallyVoucherType.values)
            ChoiceChip(
              key: Key('tally.type.${t.db}'),
              label: Text(_label(l10n, t)),
              selected: _type == t,
              onSelected: (_) => setState(() => _type = t),
            ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(
            key: const Key('tally.dates'),
            onPressed: _pickDates,
            icon: const Icon(Icons.date_range),
            label: Text('${fmt.format(_from)} – ${fmt.format(_to)}'),
          ),
          FilterChip(
            key: const Key('tally.includeExported'),
            label: Text(l10n.tallyIncludeExported),
            selected: _includeExported,
            onSelected: (v) => setState(() => _includeExported = v),
          ),
        ]),
        const SizedBox(height: 12),
        asyncBody(
          context,
          value,
          (d) => Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l10n.tallyVoucherCount(d.vouchers.length), style: theme.textTheme.titleMedium),
                if (d.vouchers.isNotEmpty)
                  Text(l10n.tallyTotal(formatInr(d.vouchers.fold<int>(0, (s, v) => s + v.amountPaise)))),
                if (d.unmapped.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(l10n.tallyUnmappedCount(d.unmapped.length), style: TextStyle(color: theme.colorScheme.error)),
                  Text(d.unmapped.take(6).map((u) => u.name).join(', '), style: theme.textTheme.bodySmall),
                  TextButton(onPressed: () => context.go('/money/tally/ledgers'), child: Text(l10n.tallyMapLedgers)),
                ],
              ]),
            ),
          ),
          onRetry: () => ref.invalidate(tallyVouchersProvider(key)),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            key: const Key('tally.export'),
            onPressed: d == null || d.vouchers.isEmpty ? null : () => _export(firmId, d),
            icon: const Icon(Icons.download),
            label: Text(l10n.tallyExportXml),
          ),
          OutlinedButton.icon(
            key: const Key('tally.daybook'),
            onPressed: () => _dayBook(firmId),
            icon: const Icon(Icons.grid_on_outlined),
            label: Text(l10n.tallyDayBook),
          ),
        ]),
        const SizedBox(height: 24),
        Text(l10n.tallyLog, style: theme.textTheme.titleMedium),
        if (logs.isEmpty) Text(l10n.tallyLogNone, style: theme.textTheme.bodySmall),
        for (final e in logs)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.history),
            title: Text('${_label(l10n, e.type)} · ${fmt.format(e.from)} – ${fmt.format(e.to)}'),
            subtitle: Text([l10n.tallyLogCount(e.count), DateFormat('d MMM, h:mm a').format(e.at), if (e.byName != null) e.byName!].join(' · ')),
          ),
      ]),
    );
  }
}
