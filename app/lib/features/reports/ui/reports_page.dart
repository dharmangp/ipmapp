import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/models/activity.dart' show dateOnly;
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../data/reports_repository.dart';
import '../logic/table_export.dart';
import '../models/report.dart';
import '../state/reports_providers.dart';
import 'report_labels.dart';
import 'schedule_sheet.dart';

/// Standard reports with a preview, PDF and Excel export; and, for `reports.manage`, the email schedules.
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  ReportKind _kind = ReportKind.projectSummary;
  String? _project;
  late DateTime _to = dateOnly(DateTime.now());
  late DateTime _from = DateTime(_to.year, _to.month);

  void _setKind(ReportKind k) => setState(() {
        _kind = k;
        if (k == ReportKind.dpr) _from = _to;
        if (k != ReportKind.dpr && _from == _to) _from = DateTime(_to.year, _to.month);
      });

  Future<void> _pickDates() async {
    final today = dateOnly(DateTime.now());
    if (_kind == ReportKind.dpr) {
      final d = await showDatePicker(context: context, initialDate: _to, firstDate: DateTime(2020), lastDate: today);
      if (d != null) setState(() => _from = _to = d);
      return;
    }
    final r = await showDateRangePicker(
        context: context, firstDate: DateTime(2020), lastDate: today, initialDateRange: DateTimeRange(start: _from, end: _to));
    if (r != null) {
      setState(() {
        _from = r.start;
        _to = r.end;
      });
    }
  }

  Future<void> _export(ReportTable t, {required bool excel}) async {
    final firm = ref.read(sessionControllerProvider).activeFirm?.name ?? '';
    final pickers = ref.read(pickersProvider);
    final base = '${t.title}-${dbDay(_from)}'.replaceAll(RegExp(r'[^A-Za-z0-9\-]+'), '-');
    await runMaterialsAction(context, () async {
      if (excel) {
        await pickers.saveFile('$base.xlsx', tableXlsx(t),
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      } else {
        await pickers.saveFile('$base.pdf', await tablePdf(t, firm), 'application/pdf');
      }
    });
  }

  Future<void> _editSchedule(String firmId, [ReportSchedule? s]) async {
    final result = await showModalBottomSheet<ReportSchedule>(
        context: context, isScrollControlled: true, builder: (_) => ScheduleSheet(firmId: firmId, schedule: s));
    if (result == null || !mounted) return;
    await runMaterialsAction(context, () => ref.read(reportsRepositoryProvider).upsertReportSchedule(firmId, result),
        after: () => ref.invalidate(reportSchedulesProvider(firmId)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final manage = ref.watch(myPermissionProvider('reports.manage')).value ?? false;
    final projects = [...?ref.watch(projectsListProvider(firmId)).value];
    final fmt = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    final needsProject = _kind == ReportKind.dpr;
    final key = (firmId, _kind, needsProject ? _project : null, _from, _to);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.reportsTitle)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in ReportKind.values)
            ChoiceChip(
              key: Key('report.kind.${k.db}'),
              label: Text(reportKindLabel(l10n, k)),
              selected: _kind == k,
              onSelected: (_) => _setKind(k),
            ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (needsProject)
            SizedBox(
              width: 280,
              child: DropdownButtonFormField<String>(
                key: const Key('report.project'),
                initialValue: projects.any((p) => p.id == _project) ? _project : null,
                decoration: InputDecoration(labelText: l10n.scheduleProject),
                items: [for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name))],
                onChanged: (v) => setState(() => _project = v),
              ),
            ),
          OutlinedButton.icon(
            key: const Key('report.dates'),
            onPressed: _pickDates,
            icon: const Icon(Icons.date_range),
            label: Text(_from == _to ? fmt.format(_from) : '${fmt.format(_from)} – ${fmt.format(_to)}'),
          ),
        ]),
        const SizedBox(height: 12),
        if (needsProject && _project == null)
          Text(l10n.reportPickProject)
        else
          asyncBody(
            context,
            ref.watch(reportTableProvider(key)),
            (t) => _Preview(table: t, onPdf: () => _export(t, excel: false), onExcel: () => _export(t, excel: true)),
            onRetry: () => ref.invalidate(reportTableProvider(key)),
          ),
        if (manage) ...[
          const SizedBox(height: 24),
          Row(children: [
            Expanded(child: Text(l10n.schedulesTitle, style: theme.textTheme.titleLarge)),
            FilledButton.tonalIcon(
              key: const Key('schedule.new'),
              onPressed: () => _editSchedule(firmId),
              icon: const Icon(Icons.add),
              label: Text(l10n.scheduleNew),
            ),
          ]),
          Text(l10n.schedulesHelp, style: theme.textTheme.bodySmall),
          asyncBody(
            context,
            ref.watch(reportSchedulesProvider(firmId)),
            (rows) => Column(children: [
              if (rows.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(l10n.schedulesNone)),
              for (final s in rows)
                ListTile(
                  key: Key('schedule.row.${s.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(s.active ? Icons.schedule_send_outlined : Icons.pause_circle_outline),
                  title: Text([
                    reportKindLabel(l10n, s.kind),
                    reportFrequencyLabel(l10n, s.frequency),
                    if (s.projectId != null) projects.where((p) => p.id == s.projectId).firstOrNull?.name ?? '',
                  ].where((x) => x.isNotEmpty).join(' · ')),
                  subtitle: Text('${s.recipients.join(', ')} · ${s.sendHour.toString().padLeft(2, '0')}:00 IST'),
                  onTap: () => _editSchedule(firmId, s),
                  trailing: IconButton(
                    key: Key('schedule.delete.${s.id}'),
                    tooltip: l10n.actionDelete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => runMaterialsAction(
                        context, () => ref.read(reportsRepositoryProvider).deleteReportSchedule(s.id!),
                        after: () => ref.invalidate(reportSchedulesProvider(firmId))),
                  ),
                ),
            ]),
            onRetry: () => ref.invalidate(reportSchedulesProvider(firmId)),
          ),
        ],
      ]),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.table, required this.onPdf, required this.onExcel});

  final ReportTable table;
  final VoidCallback onPdf;
  final VoidCallback onExcel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final t = table;
    DataRow row(List<String> cells, {bool bold = false}) => DataRow(cells: [
          for (var i = 0; i < t.columns.length; i++)
            DataCell(Text(i < cells.length ? cells[i] : '', style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null)),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.title, style: theme.textTheme.titleMedium),
            if (t.subtitle.isNotEmpty) Text(t.subtitle, style: theme.textTheme.bodySmall),
          ]),
        ),
        OutlinedButton.icon(
            key: const Key('report.pdf'), onPressed: onPdf, icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(l10n.dprPdf)),
        const SizedBox(width: 8),
        OutlinedButton.icon(
            key: const Key('report.xlsx'), onPressed: onExcel, icon: const Icon(Icons.grid_on_outlined), label: Text(l10n.reportExcel)),
      ]),
      const SizedBox(height: 8),
      if (t.rows.isEmpty)
        Text(l10n.reportEmpty)
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingTextStyle: theme.textTheme.labelLarge,
            columns: [for (final c in t.columns) DataColumn(label: Text(c))],
            rows: [
              for (final r in t.rows) row(r),
              if (t.totals != null) row(t.totals!, bold: true),
            ],
          ),
        ),
    ]);
  }
}
