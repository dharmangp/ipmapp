import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/import/column_mapping_page.dart';
import '../../../core/import/xlsx_import.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/state/projects_providers.dart';
import '../data/boq_repository.dart';
import '../models/boq.dart';
import '../state/boq_providers.dart';

enum _Target { newPhase, phase, activity }

/// A spreadsheet number (commas, spaces and ₹ allowed), or null.
num? boqNumber(String? v) {
  final t = (v ?? '').replaceAll(RegExp(r'[,\s₹]'), '');
  if (t.isEmpty) return null;
  final n = num.tryParse(t);
  return n == null || n.isNaN || n.isInfinite ? null : n;
}

/// A rupee amount as paise, rounded (formula cells often carry many decimals), or null.
int? boqPaise(String? v) {
  final n = boqNumber(v);
  return n == null ? null : (n * 100).round();
}

/// Pick an .xlsx BOQ, map its columns, choose where its lines go, import.
class BoqImportPage extends ConsumerStatefulWidget {
  const BoqImportPage({super.key, required this.projectId});

  final String projectId;

  @override
  ConsumerState<BoqImportPage> createState() => _BoqImportPageState();
}

class _BoqImportPageState extends ConsumerState<BoqImportPage> {
  List<Map<String, String>>? _rows;
  _Target _target = _Target.newPhase;
  String? _targetId;
  BoqImportResult? _result;

  Future<void> _pick() async {
    final l10n = AppLocalizations.of(context);
    final file = await ref.read(pickersProvider).spreadsheet();
    if (file == null || !mounted) return;
    final rows = await Navigator.of(context).push<List<Map<String, String>>>(MaterialPageRoute(
      builder: (ctx) => ColumnMappingPage(
        purpose: 'boq',
        bytes: file.bytes,
        onDone: (rows) => Navigator.of(ctx).pop(rows),
        fields: [
          TargetField(key: 'item', label: l10n.boqColItem, required: true, synonyms: const ['description of item', 'particulars', 'work', 'name']),
          TargetField(key: 'unit', label: l10n.boqColUnit, required: true, synonyms: const ['uom', 'units']),
          TargetField(key: 'qty', label: l10n.boqColQty, required: true, synonyms: const ['quantity', 'qty.', 'nos']),
          TargetField(key: 'code', label: l10n.boqColCode, synonyms: const ['sr no', 'sr. no.', 'item no', 's.no']),
          TargetField(key: 'category', label: l10n.boqColCategory, synonyms: const ['section', 'trade', 'group']),
          TargetField(key: 'description', label: l10n.boqColDescription, synonyms: const ['specification', 'details']),
          TargetField(key: 'room', label: l10n.boqColRoom, synonyms: const ['area', 'location', 'space']),
          TargetField(key: 'rate', label: l10n.boqColRate, synonyms: const ['unit rate', 'rate (rs)']),
          TargetField(key: 'amount', label: l10n.boqColAmount, synonyms: const ['total', 'value']),
        ],
      ),
    ));
    if (rows != null && mounted) setState(() => _rows = rows);
  }

  Map<String, dynamic> _line(Map<String, String> r) {
    Object? numOr(String? v) {
      if (v == null || v.trim().isEmpty) return null;
      return boqNumber(v) ?? v.trim();
    }

    String? t(String k) => (r[k] ?? '').trim().isEmpty ? null : r[k]!.trim();
    return {
      if (t('code') != null) 'code': t('code'),
      'item': t('item'),
      if (t('category') != null) 'category': t('category'),
      if (t('description') != null) 'description': t('description'),
      if (t('room') != null) 'room': t('room'),
      'unit': t('unit'),
      'qty': numOr(r['qty']),
      if (t('rate') != null) 'rate_paise': boqPaise(t('rate')) ?? t('rate'),
      if (t('amount') != null) 'amount_paise': boqPaise(t('amount')) ?? t('amount'),
    };
  }

  Future<void> _import() async {
    final rows = _rows!;
    final target = switch (_target) {
      _Target.newPhase => {'kind': 'new_phase'},
      _Target.phase => {'kind': 'phase', 'id': _targetId},
      _Target.activity => {'kind': 'activity', 'id': _targetId},
    };
    final r = await runMaterialsAction(
      context,
      () => ref.read(boqRepositoryProvider).importBoq(widget.projectId, {'target': target, 'lines': [for (final x in rows) _line(x)]}),
      after: () {
        refreshBoq(ref);
        refreshProject(ref, widget.projectId);
      },
    );
    if (r != null && mounted) setState(() => _result = r);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final project = ref.watch(projectDetailProvider(widget.projectId)).value;
    final phases = project?.phases ?? const [];
    final activities = [for (final ph in phases) ...ph.topLevel];
    final needsId = _target != _Target.newPhase;
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.boqImport)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(l10n.boqImportHelp),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            key: const Key('boqimport.pick'),
            onPressed: _pick,
            icon: const Icon(Icons.upload_file),
            label: Text(l10n.boqImportPick),
          ),
        ),
        if (_rows != null && r == null) ...[
          const SizedBox(height: 16),
          Text(l10n.boqRowsReady(_rows!.length), style: Theme.of(context).textTheme.titleMedium),
          RadioGroup<_Target>(
            groupValue: _target,
            onChanged: (v) => setState(() {
              _target = v ?? _Target.newPhase;
              _targetId = null;
            }),
            child: Column(children: [
              RadioListTile(key: const Key('boqimport.target.new'), value: _Target.newPhase, title: Text(l10n.boqTargetNewPhase)),
              RadioListTile(key: const Key('boqimport.target.phase'), value: _Target.phase, title: Text(l10n.boqTargetPhase)),
              RadioListTile(key: const Key('boqimport.target.activity'), value: _Target.activity, title: Text(l10n.boqTargetActivity)),
            ]),
          ),
          if (_target == _Target.phase)
            DropdownButtonFormField<String>(
              key: const Key('boqimport.phase'),
              initialValue: _targetId,
              decoration: InputDecoration(labelText: l10n.boqTargetPhase),
              items: [for (final ph in phases) DropdownMenuItem(value: ph.id, child: Text(ph.name))],
              onChanged: (v) => setState(() => _targetId = v),
            ),
          if (_target == _Target.activity)
            DropdownButtonFormField<String>(
              key: const Key('boqimport.activity'),
              initialValue: _targetId,
              decoration: InputDecoration(labelText: l10n.boqTargetActivity),
              items: [for (final a in activities) DropdownMenuItem(value: a.id, child: Text('${a.code} ${a.name}'))],
              onChanged: (v) => setState(() => _targetId = v),
            ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('boqimport.go'),
            onPressed: needsId && _targetId == null ? null : _import,
            child: Text(l10n.boqImportGo),
          ),
        ],
        if (r != null) ...[
          const SizedBox(height: 16),
          Text(l10n.boqImportResult(r.inserted, r.invalid.length, r.mismatched.length), style: Theme.of(context).textTheme.titleMedium),
          for (final i in r.invalid) Text(l10n.boqImportInvalid(i + 1)),
          for (final i in r.mismatched) Text(l10n.boqImportMismatch(i + 1)),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => context.go('/projects/${widget.projectId}?tab=boq'),
              child: Text(l10n.boqOpenTab),
            ),
          ),
        ],
      ]),
    );
  }
}
