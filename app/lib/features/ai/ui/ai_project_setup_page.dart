import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../../projects/models/project.dart';
import '../../projects/state/projects_providers.dart';
import '../../projects/ui/project_form.dart';
import '../../team/state/team_providers.dart';
import '../data/ai_repository.dart';
import '../models/ai.dart';

/// AI project setup: the project form plus a brief → a proposed plan from the firm's default template → the person
/// edits it → one save creates the project. Nothing is saved before "Create project".
class AiProjectSetupPage extends ConsumerStatefulWidget {
  const AiProjectSetupPage({super.key});

  @override
  ConsumerState<AiProjectSetupPage> createState() => _AiProjectSetupPageState();
}

class _AiProjectSetupPageState extends ConsumerState<AiProjectSetupPage> {
  final _brief = TextEditingController();
  String? _name;
  ProjectDetails? _details;
  AiProposal? _proposal;
  final _skip = <String>{};
  final _days = <String, TextEditingController>{};
  final _added = <Map<String, dynamic>>[];
  final _budget = <String, TextEditingController>{};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _brief.dispose();
    for (final c in [..._days.values, ..._budget.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _propose(String firmId, String name, ProjectDetails details) async {
    final brief = _brief.text.trim();
    if (brief.length < 10) throw const AppException(AppErrorCode.invalidInput);
    final p = AiProposal.fromJson(await ref.read(aiRepositoryProvider).draft('project_setup', firmId, {'brief': brief}));
    setState(() {
      _name = name;
      _details = details;
      _proposal = p;
      _skip
        ..clear()
        ..addAll(p.skipCodes);
      _days
        ..clear()
        ..addAll({for (final a in p.activities) a.code: TextEditingController(text: '${p.days[a.code] ?? a.defaultDays}')});
      _added
        ..clear()
        ..addAll(p.added);
      _budget
        ..clear()
        ..addAll({for (final e in p.budget.entries) e.key: TextEditingController(text: '${e.value ~/ 100}')});
    });
  }

  Map<String, dynamic> _proposalJson(bool withBudget) {
    final p = _proposal!;
    return {
      'template_id': p.templateId,
      'skip_codes': [
        for (final a in p.activities)
          if (_skip.contains(a.code)) a.code,
      ],
      'days': {
        for (final a in p.activities)
          if ((int.tryParse(_days[a.code]!.text.trim()) ?? a.defaultDays) != a.defaultDays)
            a.code: int.tryParse(_days[a.code]!.text.trim()) ?? a.defaultDays,
      },
      'add': [..._added],
      if (withBudget)
        'budget': [
          for (final e in _budget.entries)
            if (rupeesToPaise(e.value.text) != null) {'cost_head_id': e.key, 'amount_paise': rupeesToPaise(e.value.text)},
        ],
    };
  }

  bool get _daysOk => _days.values.every((c) {
    final n = int.tryParse(c.text.trim());
    return n != null && n >= 1 && n <= 365;
  });

  Future<void> _save(String firmId, bool withBudget) async {
    final l10n = AppLocalizations.of(context);
    final router = GoRouter.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await ref.read(aiRepositoryProvider).createProjectFromProposal(firmId, _name!, _details!, _proposalJson(withBudget));
      ref.invalidate(projectsListProvider(firmId));
      router.go('/projects/$id?tab=plan');
    } catch (e) {
      if (mounted) setState(() => _error = appErrorMessage(l10n, appErrorFrom(e)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final firm = ref.watch(sessionControllerProvider).activeFirm;
    if (firm == null) return const SizedBox.shrink();
    final canBudget = ref.watch(myPermissionProvider('budgets.manage')).value ?? false;
    final p = _proposal;

    final children = <Widget>[
      Text(l10n.aiSetupTitle, style: theme.textTheme.headlineSmall),
      const SizedBox(height: 16),
      if (p != null)
        Card(
          child: ListTile(
            title: Text(_name!),
            subtitle: Text(_brief.text.trim(), maxLines: 3, overflow: TextOverflow.ellipsis),
            trailing: TextButton(
              key: const Key('ai.editBrief'),
              onPressed: _saving ? null : () => setState(() => _proposal = null),
              child: Text(l10n.aiEditBrief),
            ),
          ),
        )
      else
        ProjectForm(
          initialName: _name ?? '',
          initial: _details,
          submitLabel: l10n.aiPropose,
          extra: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              key: const Key('ai.brief'),
              controller: _brief,
              minLines: 3,
              maxLines: 8,
              maxLength: 4000,
              decoration: InputDecoration(labelText: l10n.aiBrief, hintText: l10n.aiBriefHint),
            ),
          ),
          onSubmit: (name, details) => _propose(firm.id, name, details),
        ),
    ];

    if (p != null) {
      final phases = <int, List<AiActivity>>{};
      for (final a in p.activities) {
        phases.putIfAbsent(a.phaseNo, () => []).add(a);
      }
      final phaseName = {for (final a in p.activities) a.phaseNo: a.phaseName};
      children.addAll([
        const Divider(height: 32),
        Text(l10n.aiProposalTitle, style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(l10n.aiProposalHelp),
        if (p.notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(p.notes, style: theme.textTheme.bodyMedium),
          ),
        for (final e in phases.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Text(phaseName[e.key]!, style: theme.textTheme.titleMedium),
          ),
          for (final a in e.value)
            Row(
              children: [
                Checkbox(
                  key: Key('ai.act.${a.code}'),
                  value: !_skip.contains(a.code),
                  onChanged: a.optional ? (v) => setState(() => v == true ? _skip.remove(a.code) : _skip.add(a.code)) : null,
                ),
                Expanded(child: Text('${a.code} ${a.name}')),
                SizedBox(
                  width: 72,
                  child: TextField(
                    key: Key('ai.days.${a.code}'),
                    controller: _days[a.code],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: l10n.aiDays, isDense: true),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
        ],
        if (_added.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Text(l10n.aiAdded, style: theme.textTheme.titleMedium),
          ),
          for (final (i, a) in _added.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(a['name'] as String),
              subtitle: Text('${phaseName[a['phase_no']] ?? ''} · ${a['days']} ${l10n.aiDays.toLowerCase()}'),
              trailing: IconButton(
                key: Key('ai.add.remove.$i'),
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _added.removeAt(i)),
              ),
            ),
        ],
        if (canBudget && _budget.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Text(l10n.aiBudget, style: theme.textTheme.titleMedium),
          ),
          for (final e in _budget.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                key: Key('ai.budget.${e.key}'),
                controller: e.value,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: p.costHeads[e.key] ?? e.key, prefixText: '₹ '),
              ),
            ),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('ai.save'),
          onPressed: _saving || !_daysOk ? null : () => _save(firm.id, canBudget),
          child: Text(l10n.aiCreateProject),
        ),
      ]);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );
  }
}
