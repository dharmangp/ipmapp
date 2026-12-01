import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'xlsx.dart';
import 'xlsx_import.dart';

/// Lets a person match spreadsheet columns to [fields], previews the result and hands the mapped rows to
/// [onDone]. Used for catalogue and FF&E imports now, and the BOQ import later.
class ColumnMappingPage extends ConsumerStatefulWidget {
  const ColumnMappingPage({
    super.key,
    required this.purpose,
    required this.fields,
    required this.bytes,
    required this.onDone,
    this.sheets,
  });

  /// Saved column choices are remembered per purpose (for example `catalog`, `ffe`).
  final String purpose;
  final List<TargetField> fields;
  final Uint8List bytes;
  final void Function(List<Map<String, String>> rows) onDone;

  /// Already-read sheets (a CSV file); when null, [bytes] is read as an .xlsx workbook.
  final List<SheetData>? sheets;

  @override
  ConsumerState<ColumnMappingPage> createState() => _ColumnMappingPageState();
}

class _ColumnMappingPageState extends ConsumerState<ColumnMappingPage> {
  List<SheetData> _sheets = const [];
  bool _badFile = false;
  int _sheet = 0;
  int _headerRow = 0;
  Map<String, int> _mapping = {};

  @override
  void initState() {
    super.initState();
    try {
      _sheets = (widget.sheets ?? readXlsx(widget.bytes)).where((s) => s.rows.isNotEmpty).toList();
      _badFile = _sheets.isEmpty;
    } on FormatException {
      _badFile = true;
    }
    if (!_badFile) _remap();
  }

  SheetData get _data => _sheets[_sheet];

  List<String> get _header => _headerRow < _data.rows.length ? _data.rows[_headerRow] : const [];

  void _remap() {
    final header = _header;
    _mapping = guessMapping(header, widget.fields);
    ref.read(importMappingStoreProvider).load(widget.purpose, header).then((saved) {
      if (!mounted || saved == null || header != _header) return;
      final valid = {
        for (final e in saved.entries)
          if (e.value < header.length && widget.fields.any((f) => f.key == e.key)) e.key: e.value,
      };
      setState(() => _mapping = valid);
    });
  }

  String _columnLabel(int i) {
    var n = i + 1;
    var name = '';
    while (n > 0) {
      name = String.fromCharCode(65 + (n - 1) % 26) + name;
      n = (n - 1) ~/ 26;
    }
    final h = i < _header.length ? _header[i] : '';
    return h.isEmpty ? name : '$name: $h';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_badFile) {
      return Scaffold(appBar: AppBar(title: Text(l10n.importTitle)), body: Center(child: Text(l10n.importBadFile)));
    }
    final rows = applyMapping(_data, _headerRow, _mapping);
    final ready = widget.fields.where((f) => f.required).every((f) => _mapping.containsKey(f.key)) && rows.isNotEmpty;
    final mapped = [for (final f in widget.fields) if (_mapping.containsKey(f.key)) f];
    final width = _data.rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.importTitle)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_sheets.length > 1)
          DropdownButtonFormField<int>(
            initialValue: _sheet,
            decoration: InputDecoration(labelText: l10n.importSheet),
            items: [for (var i = 0; i < _sheets.length; i++) DropdownMenuItem(value: i, child: Text(_sheets[i].name))],
            onChanged: (v) => setState(() {
              _sheet = v ?? 0;
              _headerRow = 0;
              _remap();
            }),
          ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: ValueKey('header-$_sheet'),
          initialValue: _headerRow,
          decoration: InputDecoration(labelText: l10n.importHeaderRow),
          items: [
            for (var i = 0; i < _data.rows.length && i < 10; i++)
              DropdownMenuItem(
                value: i,
                child: Text('${l10n.importRowN(i + 1)} · ${_data.rows[i].where((c) => c.isNotEmpty).take(4).join(', ')}',
                    overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            _headerRow = v ?? 0;
            _remap();
          }),
        ),
        const SizedBox(height: 16),
        for (final f in widget.fields)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              SizedBox(width: 140, child: Text(f.required ? '${f.label} *' : f.label)),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButton<int>(
                  key: ValueKey('map-${f.key}'),
                  isExpanded: true,
                  value: _mapping[f.key] ?? -1,
                  items: [
                    DropdownMenuItem(value: -1, child: Text(l10n.importNotUsed)),
                    for (var i = 0; i < width; i++)
                      DropdownMenuItem(value: i, child: Text(_columnLabel(i), overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() {
                    final next = Map.of(_mapping)..remove(f.key);
                    if (v != null && v >= 0) {
                      next.removeWhere((_, col) => col == v); // a column feeds one field
                      next[f.key] = v;
                    }
                    _mapping = next;
                  }),
                ),
              ),
            ]),
          ),
        Text(l10n.importRequiredHint, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        Text(l10n.importPreview, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (mapped.isEmpty || rows.isEmpty)
          Text(l10n.importNoRows)
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [for (final f in mapped) DataColumn(label: Text(f.label))],
              rows: [
                for (final r in rows.take(5)) DataRow(cells: [for (final f in mapped) DataCell(Text(r[f.key] ?? ''))]),
              ],
            ),
          ),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const Key('import.confirm'),
            onPressed: ready
                ? () {
                    ref.read(importMappingStoreProvider).save(widget.purpose, _header, _mapping);
                    widget.onDone(rows);
                  }
                : null,
            child: Text(l10n.importRowsButton(rows.length)),
          ),
        ),
      ]),
    );
  }
}
