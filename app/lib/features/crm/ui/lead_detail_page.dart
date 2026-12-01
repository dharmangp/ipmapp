import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/launcher.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/date_field.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/models/activity.dart' show dateOnly;
import '../data/crm_repository.dart';
import '../logic/whatsapp.dart';
import '../models/lead.dart';
import '../state/crm_providers.dart';
import 'crm_labels.dart';

/// One lead: stage, follow-up, call log, Call / WhatsApp, and conversion into a project.
class LeadDetailPage extends ConsumerWidget {
  const LeadDetailPage({super.key, required this.leadId});

  final String leadId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final value = ref.watch(leadProvider((firmId, leadId)));
    return Scaffold(
      appBar: AppBar(title: Text(value.value?.name ?? l10n.leadsTitle)),
      body: asyncBody(context, value, (l) => _Body(lead: l), onRetry: () => ref.invalidate(leadProvider((firmId, leadId)))),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.lead});

  final Lead lead;

  Future<void> _act(BuildContext context, WidgetRef ref, Future<void> Function() action) =>
      runMaterialsAction(context, action, after: () => refreshLeads(ref));

  Future<void> _setStage(BuildContext context, WidgetRef ref, LeadStage s) async {
    final l10n = AppLocalizations.of(context);
    String? reason;
    if (s == LeadStage.lost) {
      reason = await showDialog<String>(context: context, builder: (_) => _ReasonDialog(title: l10n.leadLostTitle));
      if (reason == null || !context.mounted) return;
    }
    await _act(context, ref, () => ref.read(crmRepositoryProvider).setLeadStage(lead.id, s, reason));
  }

  Future<void> _logCall(BuildContext context, WidgetRef ref) async {
    final r = await showModalBottomSheet<(CallOutcome, String?, DateTime?)>(
        context: context, isScrollControlled: true, builder: (_) => const _CallSheet());
    if (r == null || !context.mounted) return;
    await _act(context, ref, () async {
      await ref.read(crmRepositoryProvider).logLeadCall(lead.id, r.$1, r.$2, r.$3);
    });
  }

  Future<void> _whatsapp(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final firm = ref.read(sessionControllerProvider).activeFirm;
    final launch = ref.read(urlLauncherProvider);
    final templates = await ref.read(messageTemplatesProvider(firm!.id).future).catchError((_) => <MessageTemplate>[]);
    if (!context.mounted) return;
    final body = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(title: Text(l10n.leadWhatsappPick, style: Theme.of(ctx).textTheme.titleMedium)),
          for (final t in templates)
            ListTile(
              key: Key('template.${t.id}'),
              title: Text(t.name),
              subtitle: Text(fillTemplate(t.body, name: lead.name, firm: firm.name), maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => Navigator.pop(ctx, fillTemplate(t.body, name: lead.name, firm: firm.name)),
            ),
          ListTile(key: const Key('template.blank'), title: Text(l10n.leadWhatsappBlank), onTap: () => Navigator.pop(ctx, '')),
        ]),
      ),
    );
    if (body == null) return;
    await launch(whatsappLink(lead.phone!, body));
  }

  Future<void> _convert(BuildContext context, WidgetRef ref) async {
    final router = GoRouter.of(context);
    final p = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _ConvertDialog(lead: lead));
    if (p == null || !context.mounted) return;
    final id = await runMaterialsAction(context, () => ref.read(crmRepositoryProvider).convertLead(lead.id, p),
        after: () => refreshLeads(ref));
    if (id != null) router.go('/projects/$id');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final l = lead;
    final day = DateFormat('EEE d MMM', Localizations.localeOf(context).toLanguageTag());
    final when = DateFormat('d MMM, h:mm a', Localizations.localeOf(context).toLanguageTag());
    final calls = ref.watch(leadCallsProvider(l.id)).value ?? const <LeadCall>[];
    final overdue = l.overdueOn(DateTime.now());
    return RefreshIndicator(
      onRefresh: () async => refreshLeads(ref),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(l.name, style: theme.textTheme.headlineSmall),
        Text([
          if (l.phone != null) l.phone!,
          if (l.email != null) l.email!,
          if (l.location != null) l.location!,
        ].join(' · ')),
        if (l.source != null || l.areaSqft != null || l.budgetPaise != null)
          Text([
            if (l.source != null) l10n.leadFrom(l.source!),
            if (l.areaSqft != null) l10n.leadArea(l.areaSqft!.toStringAsFixed(0)),
            if (l.budgetPaise != null) l10n.leadBudget(formatInr(l.budgetPaise!)),
          ].join(' · ')),
        if (l.tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(spacing: 6, children: [for (final t in l.tags) Chip(label: Text(t), visualDensity: VisualDensity.compact)]),
          ),
        if (l.ownerName != null) Text(l10n.leadOwner(l.ownerName!)),
        const SizedBox(height: 12),
        Text(l10n.leadStage, style: theme.textTheme.titleSmall),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in [...LeadStage.flow, LeadStage.lost])
            ChoiceChip(
              key: Key('lead.stage.${s.db}'),
              label: Text(leadStageLabel(l10n, s)),
              selected: l.stage == s,
              onSelected: l.projectId != null || l.stage == s ? null : (_) => _setStage(context, ref, s),
            ),
          if (l.stage == LeadStage.won) Chip(label: Text(leadStageLabel(l10n, LeadStage.won))),
        ]),
        if (l.lostReason != null) Text(l10n.leadLostBecause(l.lostReason!), style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.event, color: overdue ? theme.colorScheme.error : null),
          title: Text(l.nextFollowUp == null ? l10n.leadNoFollowUp : l10n.leadFollowUpOn(day.format(l.nextFollowUp!)),
              style: overdue ? TextStyle(color: theme.colorScheme.error) : null),
          subtitle: l.followUpNote == null ? null : Text(l.followUpNote!),
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (l.phone != null) ...[
            OutlinedButton.icon(
              key: const Key('lead.call'),
              onPressed: () => ref.read(urlLauncherProvider)(Uri.parse('tel:${l.phone}')),
              icon: const Icon(Icons.call),
              label: Text(l10n.leadCall),
            ),
            OutlinedButton.icon(
              key: const Key('lead.whatsapp'),
              onPressed: () => _whatsapp(context, ref),
              icon: const Icon(Icons.chat),
              label: Text(l10n.leadWhatsapp),
            ),
          ],
          FilledButton.tonalIcon(
            key: const Key('lead.logCall'),
            onPressed: () => _logCall(context, ref),
            icon: const Icon(Icons.phone_callback),
            label: Text(l10n.leadLogCall),
          ),
          OutlinedButton.icon(
            key: const Key('lead.edit'),
            onPressed: () => context.go('/leads/${l.id}/edit'),
            icon: const Icon(Icons.edit_outlined),
            label: Text(l10n.leadEdit),
          ),
          if (l.projectId == null && l.stage != LeadStage.lost)
            FilledButton.icon(
              key: const Key('lead.convert'),
              onPressed: () => _convert(context, ref),
              icon: const Icon(Icons.home_work_outlined),
              label: Text(l10n.leadConvert),
            ),
          if (l.projectId != null)
            FilledButton.icon(
              key: const Key('lead.openProject'),
              onPressed: () => context.go('/projects/${l.projectId}'),
              icon: const Icon(Icons.open_in_new),
              label: Text(l10n.leadOpenProject),
            ),
        ]),
        const SizedBox(height: 16),
        Text(l10n.leadCalls, style: theme.textTheme.titleMedium),
        if (calls.isEmpty) Text(l10n.leadNoCalls, style: theme.textTheme.bodySmall),
        for (final c in calls)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.phone_in_talk_outlined),
            title: Text(callOutcomeLabel(l10n, c.outcome)),
            subtitle: Text([when.format(c.at), if (c.byName != null) c.byName!, if (c.note != null) c.note!].join(' · ')),
          ),
      ]),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title});

  final String title;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('stage.reason'),
        controller: _c,
        autofocus: true,
        decoration: InputDecoration(labelText: l10n.leadLostReason),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('stage.confirm'),
          onPressed: _c.text.trim().isEmpty ? null : () => Navigator.pop(context, _c.text.trim()),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

/// Outcome, note and next follow-up; pops (outcome, note, next).
class _CallSheet extends StatefulWidget {
  const _CallSheet();

  @override
  State<_CallSheet> createState() => _CallSheetState();
}

class _CallSheetState extends State<_CallSheet> {
  CallOutcome? _outcome;
  final _note = TextEditingController();
  DateTime? _next;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.leadLogCall, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final o in CallOutcome.values)
            ChoiceChip(
              key: Key('call.outcome.${o.db}'),
              label: Text(callOutcomeLabel(l10n, o)),
              selected: _outcome == o,
              onSelected: (_) => setState(() => _outcome = o),
            ),
        ]),
        TextField(
          key: const Key('call.note'),
          controller: _note,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(labelText: l10n.leadCallNote),
        ),
        DateField(
          key: const Key('call.next'),
          label: l10n.leadNextFollowUp,
          value: _next,
          firstDate: dateOnly(DateTime.now()),
          onChanged: (d) => setState(() => _next = d),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('call.save'),
          onPressed: _outcome == null
              ? null
              : () => Navigator.pop(context, (_outcome!, _note.text.trim().isEmpty ? null : _note.text.trim(), _next)),
          child: Text(l10n.actionSave),
        ),
      ]),
    );
  }
}

/// Name, start date and site address for the new project; pops the convert_lead payload.
class _ConvertDialog extends StatefulWidget {
  const _ConvertDialog({required this.lead});

  final Lead lead;

  @override
  State<_ConvertDialog> createState() => _ConvertDialogState();
}

class _ConvertDialogState extends State<_ConvertDialog> {
  late final _name = TextEditingController(text: widget.lead.name);
  late final _address = TextEditingController(text: widget.lead.location ?? '');
  DateTime? _start = dateOnly(DateTime.now());

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.leadConvertTitle),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.leadConvertHelp),
          TextField(key: const Key('convert.name'), controller: _name, decoration: InputDecoration(labelText: l10n.leadProjectName)),
          DateField(
            key: const Key('convert.start'),
            label: l10n.leadProjectStart,
            value: _start,
            onChanged: (d) => setState(() => _start = d),
          ),
          TextField(key: const Key('convert.address'), controller: _address, decoration: InputDecoration(labelText: l10n.leadSiteAddress)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('convert.confirm'),
          onPressed: _start == null || _name.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, {
                    'name': _name.text.trim(),
                    'start_date': dbDay(_start!),
                    'site_address': _address.text.trim(),
                  }),
          child: Text(l10n.leadConvert),
        ),
      ],
    );
  }
}
