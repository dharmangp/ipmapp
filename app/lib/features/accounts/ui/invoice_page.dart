import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../team/state/team_providers.dart';
import '../data/accounts_repository.dart';
import '../logic/gst.dart';
import '../logic/invoice_pdf.dart';
import '../models/accounts.dart';
import '../state/accounts_providers.dart';
import 'bill_sheet.dart' show rupeesText;
import 'invoice_view.dart';
import 'money_labels.dart';
import 'public_invoice_page.dart' show publicInvoiceUrl;
import 'receipt_sheet.dart';

final _variationsProvider = FutureProvider.family<List<({String id, String title, int amountPaise})>, String>(
    (ref, projectId) => ref.watch(accountsRepositoryProvider).approvedVariations(projectId));

class _Line {
  _Line({String desc = '', String hsn = '', double qty = 1, String unit = '', int? rate, this.gst = 18, this.variationId, this.milestoneId, this.boqLineId})
      : desc = TextEditingController(text: desc),
        hsn = TextEditingController(text: hsn),
        qty = TextEditingController(text: qty == qty.roundToDouble() ? qty.toStringAsFixed(0) : '$qty'),
        unit = TextEditingController(text: unit),
        rate = TextEditingController(text: rate == null ? '' : rupeesText(rate));

  final TextEditingController desc;
  final TextEditingController hsn;
  final TextEditingController qty;
  final TextEditingController unit;
  final TextEditingController rate;
  double gst;
  final String? variationId;
  final String? milestoneId;
  final String? boqLineId;

  double? get qtyV => double.tryParse(qty.text.trim());
  int? get rateV => rupeesToPaise(rate.text);
  bool get ok => desc.text.trim().isNotEmpty && (qtyV ?? 0) > 0 && rateV != null;

  Map<String, dynamic> toJson() => InvoiceLine(
        description: desc.text.trim(),
        hsnSac: hsn.text.trim().isEmpty ? null : hsn.text.trim(),
        qty: qtyV!,
        unit: unit.text.trim().isEmpty ? null : unit.text.trim(),
        ratePaise: rateV!,
        gstRate: gst,
        variationId: variationId,
        milestoneId: milestoneId,
        boqLineId: boqLineId,
      ).toJson();
}

/// An invoice: an editor while it's a draft (or new), a read-only view with PDF, link and receipt once issued.
/// `invoiceId` 'new' starts a draft for [projectId]; [originalId] makes it a credit note against that invoice.
class InvoicePage extends ConsumerWidget {
  const InvoicePage({super.key, required this.invoiceId, this.projectId, this.originalId});

  final String invoiceId;
  final String? projectId;
  final String? originalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (invoiceId == 'new') {
      return _Editor(projectId: projectId!, originalId: originalId);
    }
    return asyncBody(context, ref.watch(invoiceProvider(invoiceId)), (inv) {
      if (inv.status == InvoiceStatus.draft) return _Editor(projectId: inv.projectId!, draft: inv);
      return _Issued(invoice: inv);
    }, onRetry: () => ref.invalidate(invoiceProvider(invoiceId)));
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.projectId, this.draft, this.originalId});

  final String projectId;
  final Invoice? draft;
  final String? originalId;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  late InvoiceKind _kind =
      widget.draft?.kind ?? (widget.originalId != null ? InvoiceKind.creditNote : InvoiceKind.taxInvoice);
  late final _client = TextEditingController(text: widget.draft?.clientName ?? '');
  late final _gstin = TextEditingController(text: widget.draft?.clientGstin ?? '');
  late final _address = TextEditingController(text: widget.draft?.clientAddress ?? '');
  late final _notes = TextEditingController(text: widget.draft?.notes ?? '');
  late String? _pos = widget.draft?.placeOfSupply;
  late DateTime? _due = widget.draft?.dueDate;
  late final _lines = <_Line>[
    for (final l in widget.draft?.lines ?? const <InvoiceLine>[])
      _Line(desc: l.description, hsn: l.hsnSac ?? '', qty: l.qty, unit: l.unit ?? '', rate: l.ratePaise, gst: l.gstRate,
          variationId: l.variationId, milestoneId: l.milestoneId, boqLineId: l.boqLineId),
    if (widget.draft == null) _Line(hsn: '995411', unit: 'job'),
  ];
  bool _busy = false;

  String? get _originalId => widget.draft?.originalInvoiceId ?? widget.originalId;

  bool get _ok => !_busy && _pos != null && _lines.isNotEmpty && _lines.every((l) => l.ok);

  Map<String, dynamic> _payload() => {
        if (widget.draft?.id != null) 'id': widget.draft!.id,
        'project_id': widget.projectId,
        'kind': _kind.db,
        'client_name': _client.text.trim(),
        'client_gstin': _gstin.text.trim(),
        'client_address': _address.text.trim(),
        'place_of_supply': _pos,
        if (_due != null) 'due_date': dbDay(_due!),
        'notes': _notes.text.trim(),
        if (_originalId != null) 'original_invoice_id': _originalId,
        'lines': [for (final l in _lines) l.toJson()],
      };

  Future<String?> _saveDraft() => runMaterialsAction(context, () => ref.read(accountsRepositoryProvider).saveInvoiceDraft(_payload()));

  Future<void> _save() async {
    setState(() => _busy = true);
    final id = await _saveDraft();
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) {
      refreshMoney(ref);
      context.go('/money/invoice/$id');
    }
  }

  Future<void> _issue() async {
    final l10n = AppLocalizations.of(context);
    var date = DateUtils.dateOnly(DateTime.now());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l10n.invIssue),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l10n.invIssueConfirm(shortDate(ctx, date))),
            TextButton.icon(
              icon: const Icon(Icons.event_outlined),
              label: Text(shortDate(ctx, date)),
              onPressed: () async {
                final d = await pickDate(ctx, date, last: DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 7)));
                if (d != null) setState(() => date = d);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('inv.issue.confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.invIssue)),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final id = await _saveDraft();
    if (id == null || !mounted) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    final number = await runMaterialsAction(context, () => ref.read(accountsRepositoryProvider).issueInvoice(id, date));
    if (!mounted) return;
    setState(() => _busy = false);
    refreshMoney(ref);
    if (number != null) context.go('/money/invoice/$id');
  }

  Future<void> _addMilestone() async {
    final summary = await ref.read(clientSummaryProvider(widget.projectId).future);
    if (!mounted) return;
    final open = summary.milestones.where((m) => !m.invoiced && !_lines.any((l) => l.milestoneId == m.id)).toList();
    final pick = await showDialog<Milestone>(
      context: context,
      builder: (ctx) => SimpleDialog(children: [
        for (final m in open) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, m), child: Text('${m.name} · ${formatInr(m.amountPaise)}')),
      ]),
    );
    if (pick != null) setState(() => _lines.add(_Line(desc: pick.name, hsn: '995411', unit: 'job', rate: pick.amountPaise, milestoneId: pick.id)));
  }

  Future<void> _addVariation() async {
    final vars = await ref.read(_variationsProvider(widget.projectId).future);
    if (!mounted) return;
    final pick = await showDialog<({String id, String title, int amountPaise})>(
      context: context,
      builder: (ctx) => SimpleDialog(children: [
        for (final v in vars.where((v) => !_lines.any((l) => l.variationId == v.id)))
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, v), child: Text('${v.title} · ${formatInr(v.amountPaise)}')),
      ]),
    );
    if (pick != null) setState(() => _lines.add(_Line(desc: pick.title, hsn: '995411', unit: 'job', rate: pick.amountPaise, variationId: pick.id)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final firmState = ref.watch(firmProfileProvider(firmId)).value?.stateCode;
    _pos ??= firmState;
    final intra = firmState == null || _pos == firmState;
    final valid = _lines.where((l) => l.ok).toList();
    final m = computeInvoice([for (final l in valid) (qty: l.qtyV!, ratePaise: l.rateV!, gstRate: l.gst)], intraState: intra);

    Widget field(TextEditingController c, String key, String label, {TextInputType? type, double? width}) {
      final f = TextField(
        key: Key(key),
        controller: c,
        keyboardType: type,
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
      );
      return width == null ? f : SizedBox(width: width, child: f);
    }

    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, children: [
        if (_originalId == null)
          for (final k in [InvoiceKind.taxInvoice, InvoiceKind.proforma])
            ChoiceChip(
              key: Key('inv.kind.${k.db}'),
              label: Text(invoiceTitle(l10n, k)),
              selected: _kind == k,
              onSelected: (_) => setState(() => _kind = k),
            )
        else
          Chip(label: Text(invoiceTitle(l10n, InvoiceKind.creditNote))),
      ]),
      field(_client, 'inv.client', l10n.invClientName),
      field(_gstin, 'inv.gstin', l10n.invClientGstin),
      field(_address, 'inv.address', l10n.invClientAddress),
      DropdownButtonFormField<String>(
        key: const Key('inv.pos'),
        isExpanded: true,
        initialValue: _pos,
        decoration: InputDecoration(labelText: l10n.invPlaceOfSupply),
        items: [for (final c in indianStates.keys) DropdownMenuItem(value: c, child: Text(stateLabel(c)))],
        onChanged: (v) => setState(() => _pos = v),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.event_outlined),
          label: Text(_due == null ? l10n.invDueDate : '${l10n.invDueDate}: ${shortDate(context, _due!)}'),
          onPressed: () async {
            final d = await pickDate(context, _due ?? DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 15)));
            if (d != null) setState(() => _due = d);
          },
        ),
      ),
      const SizedBox(height: 8),
      for (final (i, l) in _lines.indexed)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              Row(children: [
                Expanded(child: field(l.desc, 'inv.desc.$i', l10n.invLineDesc)),
                IconButton(
                  tooltip: l10n.invRemoveLine,
                  icon: const Icon(Icons.close),
                  onPressed: _lines.length > 1 ? () => setState(() => _lines.removeAt(i)) : null,
                ),
              ]),
              Wrap(spacing: 8, children: [
                field(l.hsn, 'inv.hsn.$i', l10n.invLineHsn, width: 110),
                field(l.qty, 'inv.qty.$i', l10n.invColQty, type: const TextInputType.numberWithOptions(decimal: true), width: 80),
                field(l.unit, 'inv.unit.$i', l10n.invLineUnit, width: 80),
                field(l.rate, 'inv.rate.$i', l10n.billLineRate, type: const TextInputType.numberWithOptions(decimal: true), width: 140),
                SizedBox(
                  width: 110,
                  child: DropdownButtonFormField<double>(
                    key: Key('inv.gst.$i'),
                    isExpanded: true,
                    initialValue: l.gst,
                    decoration: InputDecoration(labelText: l10n.billLineGst),
                    items: [for (final r in gstRates) DropdownMenuItem(value: r, child: Text('${r == r.roundToDouble() ? r.toInt() : r}'))],
                    onChanged: (v) => setState(() => l.gst = v ?? 18),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      Wrap(spacing: 8, children: [
        TextButton.icon(
          key: const Key('inv.addLine'),
          onPressed: () => setState(() => _lines.add(_Line(hsn: '995411', unit: 'job'))),
          icon: const Icon(Icons.add),
          label: Text(l10n.invAddLine),
        ),
        if (_originalId == null) ...[
          TextButton.icon(key: const Key('inv.addMilestone'), onPressed: _addMilestone, icon: const Icon(Icons.flag_outlined), label: Text(l10n.invAddMilestone)),
          TextButton.icon(key: const Key('inv.addVariation'), onPressed: _addVariation, icon: const Icon(Icons.difference_outlined), label: Text(l10n.invAddVariation)),
        ],
      ]),
      field(_notes, 'inv.notes', l10n.invNotes),
      const Divider(height: 24),
      totalsBlock(context, intraState: intra, taxable: m.taxable, cgst: m.cgst, sgst: m.sgst, igst: m.igst, roundOff: m.roundOff, total: m.total),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(key: const Key('inv.save'), onPressed: _ok ? _save : null, child: Text(l10n.invSaveDraft)),
        FilledButton(key: const Key('inv.issue'), onPressed: _ok ? _issue : null, child: Text(l10n.invIssue)),
        if (widget.draft?.id != null)
          TextButton(
            key: const Key('inv.delete'),
            onPressed: () async {
              var done = false;
              await runMaterialsAction(context, () async {
                await ref.read(accountsRepositoryProvider).deleteInvoiceDraft(widget.draft!.id!);
                done = true;
              });
              if (!context.mounted) return;
              refreshMoney(ref);
              if (done) context.go('/money?tab=invoices');
            },
            child: Text(l10n.invDeleteDraft),
          ),
      ]),
    ]);
  }
}

class _Issued extends ConsumerWidget {
  const _Issued({required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final i = invoice;
    final canManage = ref.watch(myPermissionProvider('accounts.manage')).value ?? false;
    final repo = ref.read(accountsRepositoryProvider);
    Future<void> act(Future<void> Function() f) => runMaterialsAction(context, f, after: () => refreshMoney(ref));
    final issued = i.status == InvoiceStatus.issued;

    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(i.number ?? '', style: Theme.of(context).textTheme.headlineSmall),
        Chip(label: Text(issued ? l10n.invStatusIssued : l10n.invStatusCancelled)),
        if (issued && i.kind == InvoiceKind.taxInvoice) Text(l10n.invBalance(formatInr(i.balancePaise))),
      ]),
      if (i.cancelReason != null) Text(l10n.invCancelledBecause(i.cancelReason!)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
          key: const Key('inv.pdf'),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text(l10n.invPdf),
          onPressed: () => runMaterialsAction(context, () async {
            final bytes = await invoicePdf(l10n, i, await repo.downloadLogo(i.firm.logoPath));
            return ref.read(pickersProvider).saveFile('${(i.number ?? 'invoice').replaceAll('/', '-')}.pdf', bytes, 'application/pdf');
          }),
        ),
        if (issued && i.publicToken != null)
          OutlinedButton.icon(
            key: const Key('inv.copyLink'),
            icon: const Icon(Icons.link),
            label: Text(l10n.invCopyLink),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: publicInvoiceUrl(i.publicToken!)));
              messenger.showSnackBar(SnackBar(content: Text(l10n.invLinkCopied)));
            },
          ),
        if (issued && canManage) ...[
          OutlinedButton(key: const Key('inv.resetLink'), onPressed: () => act(() => repo.resetInvoiceLink(i.id!)), child: Text(l10n.invResetLink)),
          if (i.kind == InvoiceKind.taxInvoice && i.balancePaise > 0)
            OutlinedButton(
              key: const Key('inv.receipt'),
              onPressed: () => showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => ReceiptSheet(projectId: i.projectId!, invoiceId: i.id),
              ),
              child: Text(l10n.invRecordReceipt),
            ),
          if (i.kind == InvoiceKind.taxInvoice)
            OutlinedButton(
              key: const Key('inv.creditNote'),
              onPressed: () => context.go('/money/invoice/new?project=${i.projectId}&original=${i.id}'),
              child: Text(l10n.invCreditNoteNew),
            ),
          TextButton(
            key: const Key('inv.cancel'),
            onPressed: () async {
              final reason = await askReason(context, title: l10n.invCancel, confirm: l10n.invCancel);
              if (reason != null) await act(() => repo.cancelInvoice(i.id!, reason));
            },
            child: Text(l10n.invCancel),
          ),
        ],
      ]),
      const Divider(height: 24),
      InvoiceView(invoice: i),
    ]);
  }
}
