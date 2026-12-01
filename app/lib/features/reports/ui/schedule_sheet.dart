import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../projects/state/projects_providers.dart';
import '../models/report.dart';
import 'report_labels.dart';

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

bool validEmail(String s) => _email.hasMatch(s);

/// Create or edit a report schedule; pops the [ReportSchedule] to save.
class ScheduleSheet extends ConsumerStatefulWidget {
  const ScheduleSheet({super.key, required this.firmId, this.schedule});

  final String firmId;
  final ReportSchedule? schedule;

  @override
  ConsumerState<ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends ConsumerState<ScheduleSheet> {
  late ReportKind _kind = widget.schedule?.kind ?? ReportKind.projectSummary;
  late ReportFrequency _freq = widget.schedule?.frequency ?? ReportFrequency.weekly;
  late String? _project = widget.schedule?.projectId;
  late final List<String> _to = [...?widget.schedule?.recipients];
  late int _hour = widget.schedule?.sendHour ?? 7;
  late bool _active = widget.schedule?.active ?? true;
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _setKind(ReportKind k) => setState(() {
        _kind = k;
        final allowed = frequenciesFor(k);
        if (!allowed.contains(_freq)) _freq = allowed.first;
        if (k != ReportKind.dpr) _project = null;
      });

  void _add(String raw) {
    final parts = raw.split(RegExp(r'[,;\s]+')).map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty);
    setState(() {
      for (final e in parts) {
        if (!_to.contains(e)) _to.add(e);
      }
      _input.clear();
    });
  }

  bool get _valid =>
      _to.isNotEmpty && _to.length <= 20 && _to.every(validEmail) && (_kind != ReportKind.dpr || _project != null);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final projects = _kind == ReportKind.dpr
        ? [...?ref.watch(projectsListProvider(widget.firmId)).value?.where((p) => p.status.usesSlot)]
        : const [];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.schedule == null ? l10n.scheduleNew : l10n.scheduleEdit, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l10n.scheduleReport, style: theme.textTheme.labelLarge),
          Wrap(spacing: 8, children: [
            for (final k in ReportKind.schedulable)
              ChoiceChip(
                key: Key('schedule.kind.${k.db}'),
                label: Text(reportKindLabel(l10n, k)),
                selected: _kind == k,
                onSelected: (_) => _setKind(k),
              ),
          ]),
          const SizedBox(height: 8),
          Text(l10n.scheduleFrequency, style: theme.textTheme.labelLarge),
          Wrap(spacing: 8, children: [
            for (final f in frequenciesFor(_kind))
              ChoiceChip(
                key: Key('schedule.freq.${f.db}'),
                label: Text(reportFrequencyLabel(l10n, f)),
                selected: _freq == f,
                onSelected: (_) => setState(() => _freq = f),
              ),
          ]),
          if (_kind == ReportKind.dpr)
            DropdownButtonFormField<String>(
              key: const Key('schedule.project'),
              initialValue: projects.any((p) => p.id == _project) ? _project : null,
              decoration: InputDecoration(labelText: l10n.scheduleProject),
              items: [for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name))],
              onChanged: (v) => setState(() => _project = v),
            ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('schedule.email'),
            controller: _input,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.scheduleRecipients,
              helperText: l10n.scheduleRecipientsHelp,
              suffixIcon: IconButton(
                key: const Key('schedule.email.add'),
                icon: const Icon(Icons.add),
                onPressed: () => _add(_input.text),
              ),
            ),
            onSubmitted: _add,
          ),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in _to)
              InputChip(
                key: Key('schedule.email.remove.$e'),
                label: Text(e),
                backgroundColor: validEmail(e) ? null : theme.colorScheme.errorContainer,
                avatar: validEmail(e) ? null : Icon(Icons.error_outline, size: 16, color: theme.colorScheme.error),
                onPressed: () => setState(() => _to.remove(e)),
                onDeleted: () => setState(() => _to.remove(e)),
              ),
          ]),
          if (_to.any((e) => !validEmail(e)))
            Text(l10n.scheduleBadEmail, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            key: const Key('schedule.hour'),
            initialValue: _hour,
            decoration: InputDecoration(labelText: l10n.scheduleSendHour),
            items: [
              for (var h = 0; h < 24; h++)
                DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00 IST')),
            ],
            onChanged: (v) => setState(() => _hour = v ?? _hour),
          ),
          SwitchListTile(
            key: const Key('schedule.active'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.scheduleActive),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('schedule.save'),
            onPressed: !_valid
                ? null
                : () => Navigator.pop(
                    context,
                    ReportSchedule(
                      id: widget.schedule?.id,
                      kind: _kind,
                      frequency: _freq,
                      projectId: _kind == ReportKind.dpr ? _project : null,
                      recipients: List.of(_to),
                      sendHour: _hour,
                      active: _active,
                    )),
            child: Text(l10n.actionSave),
          ),
        ]),
      ),
    );
  }
}
