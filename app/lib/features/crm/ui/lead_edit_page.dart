import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/money/money.dart';
import '../../../core/widgets/date_field.dart';
import '../../../l10n/app_localizations.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../../materials/ui/materials_helpers.dart';
import '../../projects/models/project.dart' show ProjectType;
import '../../projects/ui/project_labels.dart' show projectTypeLabel;
import '../../team/state/team_providers.dart';
import '../data/crm_repository.dart';
import '../models/lead.dart';
import '../state/crm_providers.dart';

/// Add or edit a lead. Tags are typed comma-separated.
class LeadEditPage extends ConsumerStatefulWidget {
  const LeadEditPage({super.key, this.leadId});

  final String? leadId;

  @override
  ConsumerState<LeadEditPage> createState() => _LeadEditPageState();
}

class _LeadEditPageState extends ConsumerState<LeadEditPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _source = TextEditingController();
  final _area = TextEditingController();
  final _budget = TextEditingController();
  final _location = TextEditingController();
  final _tags = TextEditingController();
  final _note = TextEditingController();
  String? _type;
  String? _owner;
  DateTime? _followUp;
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loaded = widget.leadId == null;
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _source, _area, _budget, _location, _tags, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(Lead l) {
    _loaded = true;
    _name.text = l.name;
    _phone.text = l.phone ?? '';
    _email.text = l.email ?? '';
    _source.text = l.source ?? '';
    _area.text = l.areaSqft == null ? '' : l.areaSqft!.toStringAsFixed(0);
    _budget.text = l.budgetPaise == null ? '' : (l.budgetPaise! ~/ 100).toString();
    _location.text = l.location ?? '';
    _tags.text = l.tags.join(', ');
    _note.text = l.followUpNote ?? '';
    _type = l.projectType;
    _owner = l.ownerId;
    _followUp = l.nextFollowUp;
  }

  Future<void> _save(String firmId) async {
    final router = GoRouter.of(context);
    String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final lead = <String, dynamic>{
      if (widget.leadId != null) 'id': widget.leadId,
      'name': _name.text.trim(),
      'phone': t(_phone),
      'email': t(_email),
      'source': t(_source),
      'project_type': _type,
      'area_sqft': t(_area) == null ? null : num.tryParse(_area.text.trim()),
      'budget_paise': t(_budget) == null ? null : rupeesToPaise(_budget.text),
      'location': t(_location),
      'tags': [for (final s in _tags.text.split(RegExp(r'[,;]'))) if (s.trim().isNotEmpty) s.trim()],
      'owner_id': _owner,
      'next_follow_up': _followUp == null ? null : dbDay(_followUp!),
      'follow_up_note': t(_note),
    };
    setState(() => _busy = true);
    final id = await runMaterialsAction(context, () => ref.read(crmRepositoryProvider).upsertLead(firmId, lead),
        after: () => refreshLeads(ref));
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) router.go('/leads/$id');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    if (!_loaded) {
      final v = ref.watch(leadProvider((firmId, widget.leadId!)));
      if (v.hasValue) {
        _load(v.value!);
      } else {
        return Scaffold(appBar: AppBar(title: Text(l10n.leadEdit)), body: asyncBody(context, v, (_) => const SizedBox.shrink()));
      }
    }
    final members = ref.watch(membersProvider(firmId)).value ?? const [];
    Widget field(String key, String label, TextEditingController c, {TextInputType? type, String? prefix}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            key: Key('lead.$key'),
            controller: c,
            keyboardType: type,
            decoration: InputDecoration(labelText: label, prefixText: prefix),
            onChanged: (_) => setState(() {}),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(widget.leadId == null ? l10n.leadNew : l10n.leadEdit)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        field('name', l10n.leadName, _name),
        field('phone', l10n.leadPhone, _phone, type: TextInputType.phone),
        field('email', l10n.leadEmail, _email, type: TextInputType.emailAddress),
        field('source', l10n.leadSource, _source),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DropdownButtonFormField<String?>(
            key: const Key('lead.type'),
            initialValue: _type,
            decoration: InputDecoration(labelText: l10n.leadProjectType),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(l10n.leadNotSet)),
              for (final t in ProjectType.values) DropdownMenuItem<String?>(value: t.db, child: Text(projectTypeLabel(l10n, t))),
            ],
            onChanged: (v) => setState(() => _type = v),
          ),
        ),
        field('area', l10n.leadAreaLabel, _area, type: TextInputType.number),
        field('budget', l10n.leadBudgetLabel, _budget, type: TextInputType.number, prefix: '₹ '),
        field('location', l10n.leadLocation, _location),
        field('tags', l10n.leadTagsHelp, _tags),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DropdownButtonFormField<String?>(
            key: const Key('lead.owner'),
            initialValue: members.any((m) => m.userId == _owner) ? _owner : null,
            decoration: InputDecoration(labelText: l10n.leadOwnerLabel),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(l10n.leadNotSet)),
              for (final m in members) DropdownMenuItem<String?>(value: m.userId, child: Text(m.displayName)),
            ],
            onChanged: (v) => setState(() => _owner = v),
          ),
        ),
        DateField(
          key: const Key('lead.followUp'),
          label: l10n.leadFollowUp,
          value: _followUp,
          onChanged: (d) => setState(() => _followUp = d),
        ),
        field('note', l10n.leadFollowUpNote, _note),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('lead.save'),
          onPressed: _busy || _name.text.trim().isEmpty ? null : () => _save(firmId),
          child: Text(l10n.actionSave),
        ),
      ]),
    );
  }
}
