import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/import/column_mapping_page.dart';
import '../../../core/import/csv.dart';
import '../../../core/import/xlsx.dart';
import '../../../core/import/xlsx_import.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../data/crm_repository.dart';
import '../models/lead.dart';
import '../state/crm_providers.dart';

/// Pick a .csv (or .xlsx), map its columns, import; duplicates (by phone) are reported, not added.
class LeadImportPage extends ConsumerStatefulWidget {
  const LeadImportPage({super.key});

  @override
  ConsumerState<LeadImportPage> createState() => _LeadImportPageState();
}

class _LeadImportPageState extends ConsumerState<LeadImportPage> {
  ImportResult? _result;
  List<Map<String, String>> _rows = const [];

  Future<void> _pick(String firmId) async {
    final l10n = AppLocalizations.of(context);
    final file = await ref.read(pickersProvider).document();
    if (file == null || !mounted) return;
    final List<SheetData>? sheets = file.name.toLowerCase().endsWith('.csv')
        ? [csvSheet(file.name, utf8.decode(file.bytes, allowMalformed: true))]
        : null;
    final rows = await Navigator.of(context).push<List<Map<String, String>>>(MaterialPageRoute(
      builder: (ctx) => ColumnMappingPage(
        purpose: 'leads',
        bytes: file.bytes,
        sheets: sheets,
        onDone: (rows) => Navigator.of(ctx).pop(rows),
        fields: [
          TargetField(key: 'name', label: l10n.leadName, required: true, synonyms: const ['client', 'customer', 'lead', 'full name']),
          TargetField(key: 'phone', label: l10n.leadPhone, required: true,
              synonyms: const ['mobile', 'contact', 'whatsapp', 'phone no', 'mobile no', 'number']),
          TargetField(key: 'email', label: l10n.leadEmail, synonyms: const ['e-mail', 'mail']),
          TargetField(key: 'source', label: l10n.leadSource, synonyms: const ['channel', 'referred by', 'campaign']),
          TargetField(key: 'location', label: l10n.leadLocation, synonyms: const ['city', 'area', 'address', 'locality']),
          TargetField(key: 'tags', label: l10n.leadTags, synonyms: const ['tag', 'labels', 'requirement']),
        ],
      ),
    ));
    if (rows == null || !mounted) return;
    final payload = [
      for (final r in rows)
        {
          for (final e in r.entries)
            if (e.value.trim().isNotEmpty)
              e.key: e.key == 'tags' ? [for (final t in e.value.split(RegExp(r'[,;]'))) if (t.trim().isNotEmpty) t.trim()] : e.value.trim(),
        },
    ];
    final result = await runMaterialsAction(context, () => ref.read(crmRepositoryProvider).importLeads(firmId, payload),
        after: () => refreshLeads(ref));
    if (result != null && mounted) {
      setState(() {
        _result = result;
        _rows = rows;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.leadsImport)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(l10n.leadImportHelp),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('import.pick'),
            onPressed: () => _pick(firmId),
            icon: const Icon(Icons.upload_file),
            label: Text(l10n.leadImportPick),
          ),
        ),
        if (r != null) ...[
          const SizedBox(height: 16),
          Text(l10n.leadImportResult(r.inserted, r.duplicates.length, r.invalid.length),
              style: Theme.of(context).textTheme.titleMedium),
          for (final d in r.duplicates)
            ListTile(
              dense: true,
              leading: const Icon(Icons.content_copy),
              title: Text(d.row < _rows.length ? (_rows[d.row]['name'] ?? '') : '#${d.row + 1}'),
              subtitle: Text(l10n.leadImportDuplicate(d.phone)),
            ),
          for (final i in r.invalid)
            ListTile(
              dense: true,
              leading: const Icon(Icons.block),
              title: Text(i < _rows.length ? (_rows[i]['name'] ?? '#${i + 1}') : '#${i + 1}'),
              subtitle: Text(l10n.leadImportInvalid),
            ),
        ],
      ]),
    );
  }
}
