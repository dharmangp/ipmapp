import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../data/labour_repository.dart';
import '../logic/labour_pdf.dart';
import '../models/labour.dart';
import '../state/labour_providers.dart';

/// Monthly salary sheet: generate (draft), approve (locks the month), mark paid; payslip per line.
class SalaryTab extends ConsumerStatefulWidget {
  const SalaryTab({super.key, this.initialMonth});

  final DateTime? initialMonth;

  @override
  ConsumerState<SalaryTab> createState() => _SalaryTabState();
}

class _SalaryTabState extends ConsumerState<SalaryTab> {
  late DateTime _month = DateTime((widget.initialMonth ?? DateTime.now()).year, (widget.initialMonth ?? DateTime.now()).month);

  Future<void> _act(Future<void> Function() action) =>
      runMaterialsAction(context, action, after: () => refreshLabour(ref));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final repo = ref.read(labourRepositoryProvider);
    final firmName = ref.watch(sessionControllerProvider).activeFirm?.name ?? '';
    final sheet = ref.watch(salarySheetProvider((firmId, _month)));

    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      Row(children: [
        IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1))),
        Text(DateFormat('MMMM y', Localizations.localeOf(context).toLanguageTag()).format(_month),
            style: Theme.of(context).textTheme.titleMedium),
        IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1))),
      ]),
      asyncBody(context, sheet, (s) {
        final status = s?.status;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (s == null || status == SalarySheetStatus.draft)
              OutlinedButton(
                key: const Key('salary.generate'),
                onPressed: () => _act(() async => repo.generateSalarySheet(firmId, _month)),
                child: Text(s == null ? l10n.salaryGenerate : l10n.salaryRegenerate),
              ),
            if (status == SalarySheetStatus.draft)
              FilledButton(key: const Key('salary.approve'), onPressed: () => _act(() => repo.approveSalarySheet(s!.id)),
                  child: Text(l10n.requestApprove)),
            if (status == SalarySheetStatus.approved)
              FilledButton(
                key: const Key('salary.paid'),
                onPressed: () => _act(() => repo.markSalaryPaid(s!.id, DateTime.now(), PayMode.bank)),
                child: Text(l10n.salaryMarkPaid),
              ),
            if (status != null) Chip(label: Text(l10n.salaryStatus(status.db))),
          ]),
          if (s == null) Padding(padding: const EdgeInsets.all(16), child: Text(l10n.salaryNone)),
          if (s != null)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(columns: [
                DataColumn(label: Text(l10n.itemName)),
                DataColumn(label: Text(l10n.salaryUnits), numeric: true),
                DataColumn(label: Text(l10n.salaryGross), numeric: true),
                DataColumn(label: Text(l10n.salaryOt), numeric: true),
                DataColumn(label: Text(l10n.salaryAdvance), numeric: true),
                DataColumn(label: Text(l10n.salaryNet), numeric: true),
                const DataColumn(label: SizedBox.shrink()),
              ], rows: [
                for (final line in s.lines)
                  DataRow(cells: [
                    DataCell(Text(line.workerName)),
                    DataCell(Text(line.paidUnits.toStringAsFixed(1))),
                    DataCell(Text(formatInr(line.grossPaise))),
                    DataCell(Text(formatInr(line.otPaise))),
                    DataCell(Text(formatInr(line.advanceRecoveredPaise))),
                    DataCell(Text(formatInr(line.netPaise))),
                    DataCell(IconButton(
                      key: Key('salary.payslip.${line.workerId}'),
                      tooltip: l10n.salaryPayslip,
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      onPressed: () => runMaterialsAction(context, () async {
                        final bytes = await payslipPdf(l10n, s, line, firmName);
                        return ref.read(pickersProvider).saveFile(
                            'Payslip ${line.workerName} ${DateFormat('MMM y').format(s.month)}.pdf', bytes, 'application/pdf');
                      }),
                    )),
                  ]),
              ]),
            ),
          if (s != null) Padding(padding: const EdgeInsets.all(8), child: Text(l10n.salaryTotal(formatInr(s.totalNetPaise)))),
        ]);
      }, onRetry: () => refreshLabour(ref)),
    ]);
  }
}
