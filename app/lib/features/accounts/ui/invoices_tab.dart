import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/state/projects_providers.dart';
import '../../team/state/team_providers.dart';
import '../logic/invoice_pdf.dart' show invoiceTitle;
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'money_labels.dart';

String invoiceStatusLabel(AppLocalizations l10n, InvoiceStatus s) => switch (s) {
      InvoiceStatus.draft => l10n.invStatusDraft,
      InvoiceStatus.issued => l10n.invStatusIssued,
      InvoiceStatus.cancelled => l10n.invStatusCancelled,
    };

/// One invoice row, shared by the Invoices tab and the project Money tab.
Widget invoiceTile(BuildContext context, InvoiceRow i, {bool showProject = true}) {
  final l10n = AppLocalizations.of(context);
  final overdue = i.status == InvoiceStatus.issued && i.balancePaise > 0 && i.dueDate != null &&
      i.dueDate!.isBefore(DateUtils.dateOnly(DateTime.now()));
  return Card(
    child: ListTile(
      key: Key('invoice.${i.id}'),
      title: Text('${i.number ?? invoiceTitle(l10n, i.kind)} · ${formatInr(i.totalPaise)}'),
      subtitle: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text([
          if (showProject) i.projectName,
          i.clientName,
          invoiceStatusLabel(l10n, i.status),
          if (i.issueDate != null) shortDate(context, i.issueDate!),
          if (i.status == InvoiceStatus.issued && i.kind == InvoiceKind.taxInvoice) l10n.invBalance(formatInr(i.balancePaise)),
        ].join(' · ')),
        if (overdue) flagChip(context, l10n.invOverdue),
      ]),
      onTap: () => context.push('/money/invoice/${i.id}'),
    ),
  );
}

/// Every invoice of the firm: drafts, issued, unpaid.
class InvoicesTab extends ConsumerStatefulWidget {
  const InvoicesTab({super.key});

  @override
  ConsumerState<InvoicesTab> createState() => _InvoicesTabState();
}

class _InvoicesTabState extends ConsumerState<InvoicesTab> {
  String _filter = 'all';

  Future<void> _new(String firmId) async {
    final projects = [for (final p in await ref.read(projectsListProvider(firmId).future)) if (p.status.usesSlot) p];
    if (!mounted || projects.isEmpty) return;
    final pick = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(children: [
        for (final p in projects) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, p.id), child: Text(p.name)),
      ]),
    );
    if (pick != null && mounted) context.push('/money/invoice/new?project=$pick');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final canManage = ref.watch(myPermissionProvider('accounts.manage')).value ?? false;
    final filters = {
      'all': l10n.invFilterAll,
      'draft': l10n.invFilterDraft,
      'issued': l10n.invFilterIssued,
      'unpaid': l10n.invFilterUnpaid,
    };
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              key: const Key('invoices.new'),
              onPressed: () => _new(firmId),
              icon: const Icon(Icons.add),
              label: Text(l10n.invoicesNew),
            )
          : null,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        Wrap(spacing: 8, children: [
          for (final f in filters.entries)
            ChoiceChip(
              key: Key('inv.filter.${f.key}'),
              label: Text(f.value),
              selected: _filter == f.key,
              onSelected: (_) => setState(() => _filter = f.key),
            ),
        ]),
        const SizedBox(height: 8),
        asyncBody(context, ref.watch(invoicesProvider((firmId, null, _filter))), (rows) {
          if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.invoicesEmpty));
          return Column(children: [for (final i in rows) invoiceTile(context, i)]);
        }, onRetry: () => refreshMoney(ref)),
      ]),
    );
  }
}
