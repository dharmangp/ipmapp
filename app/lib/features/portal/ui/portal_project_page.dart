import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../dpr/logic/dpr_pdf.dart';
import '../../dpr/models/dpr.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/data/projects_repository.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/models/activity.dart' show ActivityStatus;
import '../../projects/ui/project_labels.dart' show activityStatusLabel;
import '../../approvals/models/approval.dart' show ApprovalCategory, ApprovalStatus;
import '../../approvals/ui/approval_labels.dart';
import '../data/portal_repository.dart';
import '../models/portal.dart';
import '../state/portal_providers.dart';
import 'portal_widgets.dart';

enum PortalTab { progress, photos, reports, money, changes, approvals, handover, comments }

/// A client's view of one project, in tabs. Every action here is the client's own (decide, sign off, comment).
class PortalProjectPage extends ConsumerWidget {
  const PortalProjectPage({super.key, required this.projectId, this.tab});

  final String projectId;
  final String? tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v = ref.watch(portalProjectProvider(projectId));
    final selected = PortalTab.values.where((t) => t.name == tab).firstOrNull ?? PortalTab.progress;
    final labels = {
      PortalTab.progress: l10n.portalTabProgress,
      PortalTab.photos: l10n.portalTabPhotos,
      PortalTab.reports: l10n.portalTabReports,
      PortalTab.money: l10n.portalTabMoney,
      PortalTab.changes: l10n.portalTabChanges,
      PortalTab.approvals: l10n.portalTabApprovals,
      PortalTab.handover: l10n.portalTabHandover,
      PortalTab.comments: l10n.portalTabComments,
    };
    return Scaffold(
      appBar: AppBar(title: Text(v.value?.name ?? l10n.portalTitle)),
      body: asyncBody(
        context,
        v,
        (p) => DefaultTabController(
          key: ValueKey('portal.$projectId.${selected.name}'),
          length: PortalTab.values.length,
          initialIndex: selected.index,
          child: Column(children: [
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (i) => context.go('/portal/$projectId?tab=${PortalTab.values[i].name}'),
              tabs: [for (final t in PortalTab.values) Tab(key: Key('portal.tab.${t.name}'), text: labels[t])],
            ),
            const Divider(height: 1),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => refreshPortal(ref),
                child: switch (selected) {
                  PortalTab.progress => _Progress(p: p),
                  PortalTab.photos => _Photos(p: p),
                  PortalTab.reports => _Reports(p: p),
                  PortalTab.money => _Money(p: p),
                  PortalTab.changes => _Changes(p: p),
                  PortalTab.approvals => _Approvals(p: p),
                  PortalTab.handover => _Handover(p: p),
                  PortalTab.comments => _Comments(p: p),
                },
              ),
            ),
          ]),
        ),
        onRetry: () => ref.invalidate(portalProjectProvider(projectId)),
      ),
    );
  }
}

String _status(AppLocalizations l10n, String db) {
  final s = ActivityStatus.values.where((e) => e.db == db).firstOrNull;
  return s == null ? db : activityStatusLabel(l10n, s);
}

class _Progress extends StatelessWidget {
  const _Progress({required this.p});

  final PortalProject p;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final day = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(l10n.portalComplete(p.pct), style: theme.textTheme.titleLarge),
      LinearProgressIndicator(value: p.pct / 100),
      if (p.upcoming.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(l10n.portalUpcoming, style: theme.textTheme.titleMedium),
        for (final a in p.upcoming)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(a.name),
            trailing: a.plannedStart == null ? null : Text(day.format(a.plannedStart!)),
          ),
      ],
      const SizedBox(height: 16),
      for (final ph in p.phases)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(ph.name),
          subtitle: LinearProgressIndicator(value: ph.pct / 100),
          trailing: Text('${ph.pct} %'),
          children: [
            for (final a in ph.activities)
              ListTile(dense: true, title: Text(a.name), trailing: Text(_status(l10n, a.status))),
          ],
        ),
    ]);
  }
}

class _Photos extends ConsumerWidget {
  const _Photos({required this.p});

  final PortalProject p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (p.photos.isEmpty) return ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(l10n.portalNoPhotos))]);
    return GridView.extent(
      padding: const EdgeInsets.all(8),
      maxCrossAxisExtent: 180,
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: [
        for (final ph in p.photos)
          Consumer(builder: (context, ref, _) {
            final url = ref.watch(portalPhotoUrlProvider(ph.path)).value;
            return InkWell(
              onTap: url == null
                  ? null
                  : () => showDialog<void>(
                        context: context,
                        builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(url, fit: BoxFit.contain))),
                      ),
              child: url == null
                  ? const ColoredBox(color: Colors.black12)
                  : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined)),
            );
          }),
      ],
    );
  }
}

class _Reports extends ConsumerWidget {
  const _Reports({required this.p});

  final PortalProject p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final day = DateFormat('EEE d MMM y', Localizations.localeOf(context).toLanguageTag());
    if (p.reports.isEmpty) return ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(l10n.portalNoReports))]);
    return ListView(children: [
      for (final r in p.reports)
        ListTile(
          key: Key('portal.report.${r.id}'),
          leading: const Icon(Icons.assignment_outlined),
          title: Text(day.format(r.date)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _DprView(dprId: r.id, projectName: p.name, firmName: p.firmName))),
        ),
    ]);
  }
}

/// A shared DPR, read-only, with a PDF.
class _DprView extends ConsumerWidget {
  const _DprView({required this.dprId, required this.projectName, required this.firmName});

  final String dprId;
  final String projectName;
  final String firmName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final v = ref.watch(portalDprProvider(dprId));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.dprTitle), actions: [
        if (v.value case final Dpr d)
          IconButton(
            tooltip: l10n.dprPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () async {
              final bytes = await dprPdf(l10n, d, projectName, firmName);
              await ref.read(pickersProvider).saveFile('DPR-${dbDay(d.date)}.pdf', bytes, 'application/pdf');
            },
          ),
      ]),
      body: asyncBody(context, v, (d) {
        final s = d.sections;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Text(DateFormat('EEE d MMM y').format(d.date), style: Theme.of(context).textTheme.titleLarge),
          Text('1. ${l10n.dprSectionManpower}: ${l10n.dprPlannedPresent(s.manpower.planned, s.manpower.present)}'),
          const SizedBox(height: 8),
          Text('2. ${l10n.dprSectionWork}', style: Theme.of(context).textTheme.titleSmall),
          for (final w in s.work) Text('• ${w.activityName} — ${w.progressPct}%${w.note == null ? '' : ' · ${w.note}'}'),
          const SizedBox(height: 8),
          Text('3. ${l10n.dprSectionMaterial}', style: Theme.of(context).textTheme.titleSmall),
          for (final r in s.received) Text('• ${l10n.dprReceived}: ${r.item} ${r.qty} ${r.unit}'),
          for (final r in s.used) Text('• ${l10n.dprUsed}: ${r.item} ${r.qty} ${r.unit}'),
          const SizedBox(height: 8),
          Text('4. ${l10n.dprSectionIssues}', style: Theme.of(context).textTheme.titleSmall),
          if (d.fields.hindrances.isNotEmpty) Text(d.fields.hindrances),
          const SizedBox(height: 8),
          Text('5. ${l10n.dprSectionSafety}', style: Theme.of(context).textTheme.titleSmall),
          Text(d.fields.safety.isEmpty ? l10n.dprNothing : d.fields.safety),
          const SizedBox(height: 8),
          Text('6. ${l10n.dprSectionTomorrow}', style: Theme.of(context).textTheme.titleSmall),
          for (final t in s.tomorrow) Text('• ${t.name}'),
          if (d.fields.tomorrowNote.isNotEmpty) Text(d.fields.tomorrowNote),
        ]);
      }),
    );
  }
}

class _Money extends StatelessWidget {
  const _Money({required this.p});

  final PortalProject p;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final day = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(l10n.portalBalanceDue(formatInr(p.money.balanceDuePaise)), style: theme.textTheme.titleLarge),
      const SizedBox(height: 12),
      Text(l10n.portalInvoices, style: theme.textTheme.titleMedium),
      if (p.money.invoices.isEmpty) Text(l10n.portalNoInvoices, style: theme.textTheme.bodySmall),
      for (final i in p.money.invoices)
        ListTile(
          key: Key('portal.invoice.${i.id}'),
          contentPadding: EdgeInsets.zero,
          leading: Icon(i.kind == 'credit_note' ? Icons.receipt_long_outlined : Icons.description_outlined),
          title: Text(i.number ?? ''),
          subtitle: Text([
            if (i.issueDate != null) day.format(i.issueDate!),
            formatInr(i.totalPaise),
            if (i.kind == 'tax_invoice') l10n.portalInvoiceBalance(formatInr(i.balancePaise)),
          ].join(' · ')),
          trailing: i.publicToken == null ? null : const Icon(Icons.chevron_right),
          onTap: i.publicToken == null ? null : () => context.go('/i/${i.publicToken}'),
        ),
      const SizedBox(height: 12),
      Text(l10n.portalPayments, style: theme.textTheme.titleMedium),
      if (p.money.receipts.isEmpty) Text(l10n.portalNoPayments, style: theme.textTheme.bodySmall),
      for (final r in p.money.receipts)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(formatInr(r.amountPaise)),
          subtitle: Text('${day.format(r.receivedOn)} · ${r.mode}'),
        ),
    ]);
  }
}

class _Changes extends ConsumerWidget {
  const _Changes({required this.p});

  final PortalProject p;

  Future<void> _decide(BuildContext context, WidgetRef ref, PortalVariation v, bool approve) async {
    final l10n = AppLocalizations.of(context);
    String? reason;
    if (!approve) {
      reason = await showDialog<String>(
          context: context,
          builder: (_) => ReasonDialog(title: l10n.portalRejectChange, label: l10n.portalReason, confirm: l10n.portalReject));
      if (reason == null || !context.mounted) return;
    }
    await runMaterialsAction(context, () => ref.read(portalRepositoryProvider).clientDecideVariation(v.id, approve, reason),
        after: () => refreshPortal(ref));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (p.variations.isEmpty) return ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(l10n.portalNoChanges))]);
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final v in p.variations)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.title, style: Theme.of(context).textTheme.titleSmall),
              if (v.description != null) Text(v.description!),
              Text(formatInr(v.amountPaise)),
              if (!v.awaitingClient)
                Text([
                  v.status == 'approved' ? l10n.portalApproved : l10n.portalRejected,
                  if (v.clientComment != null) '“${v.clientComment}”',
                ].join(' · ')),
              if (v.awaitingClient)
                Wrap(spacing: 8, children: [
                  FilledButton(key: Key('variation.approve.${v.id}'), onPressed: () => _decide(context, ref, v, true), child: Text(l10n.portalApprove)),
                  OutlinedButton(key: Key('variation.reject.${v.id}'), onPressed: () => _decide(context, ref, v, false), child: Text(l10n.portalReject)),
                ]),
            ]),
          ),
        ),
    ]);
  }
}

class _Approvals extends StatelessWidget {
  const _Approvals({required this.p});

  final PortalProject p;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (p.approvals.isEmpty) return ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(l10n.portalNoApprovals))]);
    return ListView(children: [
      for (final a in p.approvals)
        ListTile(
          key: Key('portal.approval.${a.id}'),
          leading: Icon(a.status == 'approved' ? Icons.lock : Icons.palette_outlined),
          title: Text(a.title),
          subtitle: Text([
            if (a.room != null) a.room!,
            approvalCategoryLabel(l10n, ApprovalCategory.fromDb(a.category)),
            approvalStatusLabel(l10n, ApprovalStatus.fromDb(a.status)),
            'R${a.revision}',
          ].join(' · ')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/portal/approvals/${a.id}'),
        ),
    ]);
  }
}

class _Handover extends ConsumerWidget {
  const _Handover({required this.p});

  final PortalProject p;

  Future<void> _sign(BuildContext context, WidgetRef ref, SignoffKind kind, bool accept) async {
    final l10n = AppLocalizations.of(context);
    String? comment;
    if (!accept) {
      comment = await showDialog<String>(
          context: context, builder: (_) => ReasonDialog(title: l10n.portalNotYet, label: l10n.portalWhatsMissing, confirm: l10n.actionSave));
      if (comment == null || !context.mounted) return;
    }
    await runMaterialsAction(context, () => ref.read(portalRepositoryProvider).clientSignoff(p.id, kind, accept, comment),
        after: () => refreshPortal(ref));
  }

  Widget _signoff(BuildContext context, WidgetRef ref, SignoffKind kind, String title, Signoff? last, {String? blocked}) {
    final l10n = AppLocalizations.of(context);
    final when = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          if (last != null)
            Text([
              last.accepted ? l10n.portalSignedOff : l10n.portalNotSignedOff,
              when.format(last.at),
              if (last.comment != null) '“${last.comment}”',
            ].join(' · ')),
          if (blocked != null) Text(blocked, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            FilledButton(
              key: Key('signoff.${kind.db}.accept'),
              onPressed: blocked != null ? null : () => _sign(context, ref, kind, true),
              child: Text(l10n.portalAccept),
            ),
            OutlinedButton(
              key: Key('signoff.${kind.db}.reject'),
              onPressed: () => _sign(context, ref, kind, false),
              child: Text(l10n.portalNotYet),
            ),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(l10n.portalSnagList, style: Theme.of(context).textTheme.titleMedium),
      if (p.snags.isEmpty) Text(l10n.portalNoSnags, style: Theme.of(context).textTheme.bodySmall),
      for (final s in p.snags)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(s.status == 'open' ? Icons.radio_button_unchecked : Icons.check_circle_outline),
          title: Text(s.title),
          subtitle: s.room == null ? null : Text(s.room!),
        ),
      const SizedBox(height: 8),
      _signoff(context, ref, SignoffKind.snagList, l10n.portalSnagSignoff, p.snagSignoff),
      _signoff(context, ref, SignoffKind.handover, l10n.portalHandoverSignoff, p.handoverSignoff,
          blocked: p.openSnags > 0 ? l10n.portalSnagsOpen : null),
    ]);
  }
}

class _Comments extends ConsumerStatefulWidget {
  const _Comments({required this.p});

  final PortalProject p;

  @override
  ConsumerState<_Comments> createState() => _CommentsState();
}

class _CommentsState extends ConsumerState<_Comments> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _c.text.trim();
    if (body.isEmpty) return;
    final id = await runMaterialsAction(context, () => ref.read(projectsRepositoryProvider).addComment(widget.p.id, body),
        after: () => refreshPortal(ref));
    if (id != null && mounted) setState(_c.clear);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final when = DateFormat('d MMM, h:mm a', Localizations.localeOf(context).toLanguageTag());
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (widget.p.comments.isEmpty) Text(l10n.portalNoComments),
          for (final c in widget.p.comments)
            Align(
              alignment: c.mine ? Alignment.centerRight : Alignment.centerLeft,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.body),
                    Text([if (c.authorName != null) c.authorName!, when.format(c.createdAt)].join(' · '),
                        style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          Expanded(
            child: TextField(
              key: const Key('comment.input'),
              controller: _c,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(hintText: l10n.portalCommentHint),
              onChanged: (_) => setState(() {}),
            ),
          ),
          IconButton(key: const Key('comment.send'), tooltip: l10n.portalSend, onPressed: _send, icon: const Icon(Icons.send)),
        ]),
      ),
    ]);
  }
}
