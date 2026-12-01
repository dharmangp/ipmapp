import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/models/project.dart';
import '../../team/state/team_providers.dart';
import '../data/accounts_repository.dart';
import '../logic/invoice_pdf.dart' show receiptPdf;
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'bill_sheet.dart' show rupeesText;
import 'invoices_tab.dart' show invoiceTile;
import 'money_labels.dart';
import 'receipt_sheet.dart';

/// A project's money: budget vs spent per cost head, and the client side (milestones, invoices, receipts, balance).
class ProjectMoneyTab extends ConsumerWidget {
  const ProjectMoneyTab({super.key, required this.project});

  final ProjectDetail project;

  Widget _title(BuildContext context, String text, [Widget? action]) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Row(children: [Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)), ?action]),
      );

  Future<void> _editBudgets(BuildContext context, WidgetRef ref, List<BudgetLine> lines) async {
    final l10n = AppLocalizations.of(context);
    final ctl = {for (final b in lines) b.costHeadId: TextEditingController(text: b.budgetPaise == null ? '' : rupeesText(b.budgetPaise!))};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.pmEditBudgets),
        content: SizedBox(
          width: 360,
          child: ListView(shrinkWrap: true, children: [
            for (final b in lines)
              TextField(
                key: Key('budget.edit.${b.costHeadId}'),
                controller: ctl[b.costHeadId],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: b.name),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
          FilledButton(key: const Key('budget.save'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.actionSave)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final amounts = {for (final e in ctl.entries) e.key: rupeesToPaise(e.value.text) ?? 0};
    await runMaterialsAction(context, () => ref.read(accountsRepositoryProvider).setProjectBudgets(project.id, amounts),
        after: () => refreshMoney(ref));
  }

  Future<void> _editMilestones(BuildContext context, WidgetRef ref, List<Milestone> current) async {
    final l10n = AppLocalizations.of(context);
    final rows = <({Milestone? m, TextEditingController name, TextEditingController amount})>[
      for (final m in current) (m: m, name: TextEditingController(text: m.name), amount: TextEditingController(text: rupeesText(m.amountPaise))),
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l10n.pmEditMilestones),
          content: SizedBox(
            width: 420,
            child: ListView(shrinkWrap: true, children: [
              for (final (i, r) in rows.indexed)
                Row(children: [
                  Expanded(
                    child: TextField(
                      key: Key('ms.name.$i'),
                      controller: r.name,
                      enabled: !(r.m?.invoiced ?? false),
                      decoration: InputDecoration(labelText: l10n.pmMilestoneName),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      key: Key('ms.amount.$i'),
                      controller: r.amount,
                      enabled: !(r.m?.invoiced ?? false),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: l10n.pmMilestoneAmount),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: (r.m?.invoiced ?? false) ? null : () => setState(() => rows.removeAt(i)),
                  ),
                ]),
              TextButton.icon(
                key: const Key('ms.add'),
                onPressed: () => setState(() => rows.add((m: null, name: TextEditingController(), amount: TextEditingController()))),
                icon: const Icon(Icons.add),
                label: Text(l10n.pmAddMilestone),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('ms.save'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.actionSave)),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final out = [
      for (final r in rows)
        if (r.name.text.trim().isNotEmpty && (rupeesToPaise(r.amount.text) ?? 0) > 0)
          Milestone(id: r.m?.id, name: r.name.text.trim(), amountPaise: rupeesToPaise(r.amount.text)!, dueDate: r.m?.dueDate),
    ];
    await runMaterialsAction(context, () => ref.read(accountsRepositoryProvider).setBillingMilestones(project.id, out),
        after: () => refreshMoney(ref));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    bool can(String key) => ref.watch(myPermissionProvider(key)).value ?? false;
    final canAccounts = can('accounts.manage');
    final seesClient = canAccounts || can('money.view');
    final canBudget = can('budgets.manage');
    final seesSpend = seesClient || canBudget || can('expenses.view');
    final error = Theme.of(context).colorScheme.error;
    final name = Uri.encodeQueryComponent(project.name);

    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 96), children: [
      if (seesSpend)
        asyncBody(context, ref.watch(projectSpendProvider(project.id)), (lines) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _title(
                  context,
                  l10n.pmBudgetTitle,
                  canBudget
                      ? TextButton(key: const Key('budget.edit'), onPressed: () => _editBudgets(context, ref, lines), child: Text(l10n.pmEditBudgets))
                      : null,
                ),
                for (final b in lines)
                  if (b.budgetPaise != null || b.spentPaise > 0)
                    Card(
                      key: Key('budget.row.${b.costHeadId}'),
                      child: ListTile(
                        title: Text(b.name),
                        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(b.budgetPaise == null
                              ? l10n.pmSpentNoBudget(formatInr(b.spentPaise))
                              : l10n.pmSpentOf(formatInr(b.spentPaise), formatInr(b.budgetPaise!))),
                          if (b.budgetPaise != null && b.budgetPaise! > 0)
                            LinearProgressIndicator(
                              value: (b.spentPaise / b.budgetPaise!).clamp(0, 1).toDouble(),
                              color: b.over ? error : null,
                            ),
                          if (b.committedPaise > 0) Text(l10n.pmCommitted(formatInr(b.committedPaise))),
                        ]),
                        trailing: b.over ? Icon(Icons.warning_amber_rounded, key: Key('budget.over.${b.costHeadId}'), color: error) : null,
                      ),
                    ),
              ],
            )),
      if (seesClient)
        asyncBody(context, ref.watch(clientSummaryProvider(project.id)), (s) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _title(context, l10n.pmClient),
                Wrap(spacing: 16, runSpacing: 4, children: [
                  Text('${l10n.pmContract}: ${formatInr(s.contractPaise)}'),
                  Text('${l10n.pmInvoiced}: ${formatInr(s.invoicedPaise)}'),
                  Text('${l10n.pmReceived}: ${formatInr(s.receivedPaise)}'),
                ]),
                const SizedBox(height: 4),
                Text(l10n.pmBalanceDue(formatInr(s.balanceDuePaise)), key: const Key('client.balance'),
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (canAccounts) ...[
                    FilledButton.icon(
                      key: const Key('pm.newInvoice'),
                      onPressed: () => context.push('/money/invoice/new?project=${project.id}'),
                      icon: const Icon(Icons.add),
                      label: Text(l10n.invoicesNew),
                    ),
                    OutlinedButton(
                      key: const Key('pm.receipt'),
                      onPressed: () => showModalBottomSheet<bool>(
                        context: context,
                        isScrollControlled: true,
                        showDragHandle: true,
                        builder: (_) => ReceiptSheet(projectId: project.id),
                      ),
                      child: Text(l10n.invRecordReceipt),
                    ),
                  ],
                  OutlinedButton(
                    key: const Key('pm.clientLedger'),
                    onPressed: () => context.push('/ledger/client/${project.id}?name=$name'),
                    child: Text(l10n.pmClientLedger),
                  ),
                  OutlinedButton(
                    key: const Key('pm.projectLedger'),
                    onPressed: () => context.push('/ledger/project/${project.id}?name=$name'),
                    child: Text(l10n.pmProjectLedger),
                  ),
                ]),
                _title(
                  context,
                  l10n.pmMilestones,
                  canBudget || canAccounts
                      ? TextButton(key: const Key('ms.edit'), onPressed: () => _editMilestones(context, ref, s.milestones), child: Text(l10n.pmEditMilestones))
                      : null,
                ),
                for (final m in s.milestones)
                  ListTile(
                    dense: true,
                    title: Text('${m.name} · ${formatInr(m.amountPaise)}'),
                    subtitle: m.invoiceNumber == null ? null : Text(l10n.pmInvoicedAs(m.invoiceNumber!)),
                    trailing: m.paid ? Chip(label: Text(l10n.pmPaid)) : null,
                  ),
                _title(context, l10n.pmInvoices),
                asyncBody(context, ref.watch(invoicesProvider((firmId, project.id, 'all'))),
                    (rows) => Column(children: [for (final i in rows) invoiceTile(context, i, showProject: false)])),
                _title(context, l10n.pmReceipts),
                for (final r in s.receipts)
                  ListTile(
                    dense: true,
                    title: Text('${r.number} · ${formatInr(r.amountPaise)}'),
                    subtitle: Text([
                      shortDate(context, r.receivedOn),
                      payModeLabel(l10n, r.mode),
                      if (r.reference != null) r.reference!,
                      for (final a in r.allocations) a.invoiceNumber,
                      if (r.cancelled) l10n.invStatusCancelled,
                    ].join(' · ')),
                    trailing: Wrap(children: [
                      if (canAccounts && !r.cancelled && r.unallocatedPaise > 0)
                        TextButton(
                          key: Key('receipt.apply.${r.id}'),
                          onPressed: () async {
                            final invoices = await ref.read(invoicesProvider((firmId, project.id, 'all')).future);
                            if (!context.mounted) return;
                            final map = await showApplyDialog(context, title: l10n.applyReceipt, availablePaise: r.unallocatedPaise, rows: [
                              for (final i in invoices)
                                if (i.kind == InvoiceKind.taxInvoice && i.status == InvoiceStatus.issued && i.balancePaise > 0)
                                  (id: i.id, label: i.number ?? '', maxPaise: i.balancePaise),
                            ]);
                            if (map == null || !context.mounted) return;
                            await runMaterialsAction(context, () => ref.read(accountsRepositoryProvider).allocateReceipt(r.id, map),
                                after: () => refreshMoney(ref));
                          },
                          child: Text(l10n.applyReceipt),
                        ),
                      IconButton(
                        tooltip: l10n.receiptPdf,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        onPressed: () => runMaterialsAction(context, () async {
                          final repo = ref.read(accountsRepositoryProvider);
                          final profile = await ref.read(firmProfileProvider(firmId).future);
                          final firm = InvoiceFirm(name: profile.displayName, address: profile.address, gstin: profile.gstin,
                              phone: profile.phone, email: profile.email, logoPath: profile.logoPath);
                          final bytes = await receiptPdf(l10n, r, firm, project.details.clientName ?? project.name,
                              await repo.downloadLogo(profile.logoPath));
                          return ref.read(pickersProvider).saveFile('${r.number.replaceAll('/', '-')}.pdf', bytes, 'application/pdf');
                        }),
                      ),
                      if (canAccounts && !r.cancelled)
                        IconButton(
                          tooltip: l10n.receiptCancel,
                          icon: const Icon(Icons.block),
                          onPressed: () async {
                            final reason = await askReason(context, title: l10n.receiptCancel, confirm: l10n.receiptCancel);
                            if (reason == null || !context.mounted) return;
                            await runMaterialsAction(context, () => ref.read(accountsRepositoryProvider).cancelReceipt(r.id, reason),
                                after: () => refreshMoney(ref));
                          },
                        ),
                    ]),
                  ),
              ],
            )),
    ]);
  }
}
