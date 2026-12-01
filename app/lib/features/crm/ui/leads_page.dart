import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/import/csv.dart';
import '../../../l10n/app_localizations.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../data/crm_repository.dart';
import '../models/lead.dart';
import '../state/crm_providers.dart';
import 'crm_labels.dart';

/// The pipeline: Today / Tomorrow / Overdue / Open / All, a stage filter and a search, with import and export.
class LeadsPage extends ConsumerStatefulWidget {
  const LeadsPage({super.key, this.view});

  final String? view;

  @override
  ConsumerState<LeadsPage> createState() => _LeadsPageState();
}

class _LeadsPageState extends ConsumerState<LeadsPage> {
  static const views = ['today', 'tomorrow', 'overdue', 'open', 'all'];
  late String _view = views.contains(widget.view) ? widget.view! : 'today';
  LeadStage? _stage;
  String _query = '';

  Future<void> _export(String firmId) async {
    final l10n = AppLocalizations.of(context);
    final pickers = ref.read(pickersProvider);
    await runMaterialsAction(context, () async {
      final rows = await ref.read(crmRepositoryProvider).exportLeads(firmId);
      final csv = toCsv([
        [l10n.leadName, l10n.leadPhone, l10n.leadEmail, l10n.leadSource, l10n.leadStage, l10n.leadFollowUp, l10n.leadLocation, l10n.leadTags],
        for (final l in rows)
          [
            l.name, l.phone ?? '', l.email ?? '', l.source ?? '', leadStageLabel(l10n, l.stage),
            l.nextFollowUp == null ? '' : dbDay(l.nextFollowUp!), l.location ?? '', l.tags.join(', '),
          ],
      ]);
      await pickers.saveFile('leads-${dbDay(DateTime.now())}.csv', Uint8List.fromList(utf8.encode(csv)), 'text/csv');
    });
  }

  bool _matches(Lead l) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return l.name.toLowerCase().contains(q) ||
        (digits.length >= 3 && (l.phone ?? '').contains(digits)) ||
        l.tags.any((t) => t.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final day = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    final today = DateTime.now();
    final labels = {
      'today': l10n.leadsToday,
      'tomorrow': l10n.leadsTomorrow,
      'overdue': l10n.leadsOverdue,
      'open': l10n.leadsOpen,
      'all': l10n.leadsAll,
    };
    final key = (firmId, _view, _stage);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.leadsTitle), actions: [
        IconButton(
          key: const Key('leads.import'),
          tooltip: l10n.leadsImport,
          onPressed: () => context.go('/leads/import'),
          icon: const Icon(Icons.upload_file),
        ),
        IconButton(
          key: const Key('leads.export'),
          tooltip: l10n.leadsExport,
          onPressed: () => _export(firmId),
          icon: const Icon(Icons.download),
        ),
        IconButton(
          key: const Key('leads.templates'),
          tooltip: l10n.msgTemplatesTitle,
          onPressed: () => context.go('/settings/message-templates'),
          icon: const Icon(Icons.chat_outlined),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('leads.new'),
        onPressed: () => context.go('/leads/new'),
        icon: const Icon(Icons.person_add_alt),
        label: Text(l10n.leadNew),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            for (final v in views)
              ChoiceChip(
                key: Key('leads.view.$v'),
                label: Text(labels[v]!),
                selected: _view == v,
                onSelected: (_) => setState(() => _view = v),
              ),
          ]),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(children: [
            for (final s in LeadStage.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  key: Key('leads.stage.${s.db}'),
                  label: Text(leadStageLabel(l10n, s)),
                  selected: _stage == s,
                  onSelected: (on) => setState(() => _stage = on ? s : null),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            key: const Key('leads.search'),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: l10n.leadsSearch, isDense: true),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => ref.invalidate(leadsProvider(key)),
            child: asyncBody(
              context,
              ref.watch(leadsProvider(key)),
              (all) {
                final rows = all.where(_matches).toList();
                if (rows.isEmpty) {
                  return ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(l10n.leadsNone))]);
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final l = rows[i];
                    final overdue = l.overdueOn(today);
                    return ListTile(
                      key: Key('lead.row.${l.id}'),
                      title: Text(l.name),
                      subtitle: Text([
                        leadStageLabel(l10n, l.stage),
                        if (l.phone != null) l.phone!,
                        if (l.lastCall != null) l10n.leadLastCall(callOutcomeLabel(l10n, l.lastCall!.outcome)),
                      ].join(' · ')),
                      trailing: l.nextFollowUp == null
                          ? null
                          : Text(
                              day.format(l.nextFollowUp!),
                              key: Key('lead.followUp.${l.id}'),
                              style: overdue ? TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.w600) : null,
                            ),
                      onTap: () => context.go('/leads/${l.id}'),
                    );
                  },
                );
              },
              onRetry: () => ref.invalidate(leadsProvider(key)),
            ),
          ),
        ),
      ]),
    );
  }
}
