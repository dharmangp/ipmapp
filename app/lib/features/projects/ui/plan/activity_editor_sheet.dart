import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/widgets/date_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../models/activity.dart';
import '../../models/project.dart';

/// Manager-only editor for one activity. Pops `true` after any saved change. Field keys: `editor.<field>`.
class ActivityEditorSheet extends ConsumerStatefulWidget {
  const ActivityEditorSheet({super.key, required this.project, required this.activity});

  final ProjectDetail project;
  final Activity activity;

  @override
  ConsumerState<ActivityEditorSheet> createState() => _ActivityEditorSheetState();
}

class _ActivityEditorSheetState extends ConsumerState<ActivityEditorSheet> {
  Activity get a => widget.activity;
  late final _name = TextEditingController(text: a.name);
  late final _rooms = TextEditingController(text: a.rooms.join(', '));
  late final _notes = TextEditingController(text: a.notes ?? '');
  late final _subtask = TextEditingController();
  late String? _owner = a.ownerId;
  late bool _optional = a.optional;
  late final Set<String> _deps = a.dependsOn.toSet();
  late DateTime? _start = a.plannedStart;
  late DateTime? _end = a.plannedEnd;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _subtask.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_name, _rooms, _notes, _subtask]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _roomList => [for (final r in _rooms.text.split(',')) if (r.trim().isNotEmpty) r.trim()];

  Map<String, dynamic> get _patch => {
        if (_name.text.trim() != a.name) 'name': _name.text.trim(),
        if (_roomList.join('|') != a.rooms.join('|')) 'rooms': _roomList,
        if (_owner != a.ownerId) 'owner_id': _owner,
        if ((_notes.text.trim().isEmpty ? null : _notes.text.trim()) != a.notes) 'notes': _notes.text.trim(),
        if (_optional != a.optional) 'optional': _optional,
      };

  bool get _depsChanged => _deps.length != a.dependsOn.length || !_deps.containsAll(a.dependsOn);
  bool get _datesChanged => _start != a.plannedStart || _end != a.plannedEnd;
  bool get _datesBad => _start == null || _end == null || _end!.isBefore(_start!);

  Future<void> _run(Future<String?> Function() action) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final message = await action();
      if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
      if (mounted) Navigator.of(context).maybePop(true);
    } catch (e) {
      if (mounted) setState(() => _error = appErrorMessage(l10n, appErrorFrom(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _run(() async {
        final l10n = AppLocalizations.of(context);
        final repo = ref.read(projectsRepositoryProvider);
        final patch = _patch;
        if (patch.isNotEmpty) await repo.updateActivity(a.id, patch);
        if (_depsChanged) await repo.setDependencies(a.id, _deps.toList());
        if (_datesChanged) {
          final moved = await repo.reschedule(a.id, _start!, _end!);
          if (moved > 1) return l10n.activitiesMoved(moved);
        }
        return null;
      });

  Future<void> _move(int delta) => _run(() async {
        final phase = widget.project.phases.firstWhere((p) => p.id == a.phaseId);
        final ids = [for (final x in phase.topLevel) x.id];
        final i = ids.indexOf(a.id);
        final j = i + delta;
        if (i < 0 || j < 0 || j >= ids.length) return null;
        ids
          ..removeAt(i)
          ..insert(j, a.id);
        await ref.read(projectsRepositoryProvider).reorderActivities(a.phaseId, ids);
        return null;
      });

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.activityDeleteTitle(a.name)),
        content: Text(l10n.activityDeleteBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l10n.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l10n.actionDelete)),
        ],
      ),
    );
    if (ok == true) {
      await _run(() async {
        await ref.read(projectsRepositoryProvider).deleteActivity(a.id);
        return null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final others = [for (final x in widget.project.allActivities) if (x.id != a.id) x];

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.activityEditTitle(a.code), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(key: const Key('editor.name'), controller: _name, decoration: InputDecoration(labelText: l10n.activityName)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('editor.rooms'),
            controller: _rooms,
            decoration: InputDecoration(labelText: l10n.activityRooms, helperText: l10n.activityRoomsHint),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: const Key('editor.owner'),
            initialValue: widget.project.members.any((m) => m.userId == _owner) ? _owner : null,
            decoration: InputDecoration(labelText: l10n.activityOwner),
            items: [
              DropdownMenuItem(value: null, child: Text(l10n.activityNoOwner)),
              for (final m in widget.project.members) DropdownMenuItem(value: m.userId, child: Text(m.displayName)),
            ],
            onChanged: (v) => setState(() => _owner = v),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('editor.notes'),
            controller: _notes,
            maxLines: 2,
            decoration: InputDecoration(labelText: l10n.activityNotes),
          ),
          SwitchListTile(
            key: const Key('editor.optional'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.activityOptional),
            value: _optional,
            onChanged: (v) => setState(() => _optional = v),
          ),
          Row(children: [
            Expanded(
              child: DateField(
                key: const Key('editor.start'),
                label: l10n.activityStart,
                value: _start,
                onChanged: (d) => setState(() => _start = d),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DateField(
                key: const Key('editor.end'),
                label: l10n.activityEnd,
                value: _end,
                errorText: _start != null && _end != null && _end!.isBefore(_start!) ? l10n.errorInvalidDates : null,
                onChanged: (d) => setState(() => _end = d),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Text(l10n.activityDependsOn, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final o in others)
              FilterChip(
                key: Key('editor.dep.${o.id}'),
                label: Text('${o.code} ${o.name}'),
                selected: _deps.contains(o.id),
                onSelected: (on) => setState(() => on ? _deps.add(o.id) : _deps.remove(o.id)),
              ),
          ]),
          if (a.parentId == null) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('editor.subtaskName'),
                  controller: _subtask,
                  decoration: InputDecoration(labelText: l10n.activitySubtaskName),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('editor.addSubtask'),
                onPressed: _busy || _subtask.text.trim().isEmpty
                    ? null
                    : () => _run(() async {
                          await ref
                              .read(projectsRepositoryProvider)
                              .addActivity(a.phaseId, _subtask.text.trim(), 1, parentId: a.id);
                          return null;
                        }),
                icon: const Icon(Icons.subdirectory_arrow_right),
                label: Text(l10n.activityAddSubtask),
              ),
            ]),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, key: const Key('editor.error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 12),
          Row(children: [
            if (a.parentId == null) ...[
              IconButton(key: const Key('editor.moveUp'), tooltip: l10n.activityMoveUp, onPressed: _busy ? null : () => _move(-1), icon: const Icon(Icons.arrow_upward)),
              IconButton(key: const Key('editor.moveDown'), tooltip: l10n.activityMoveDown, onPressed: _busy ? null : () => _move(1), icon: const Icon(Icons.arrow_downward)),
            ],
            if (a.kind == ActivityKind.standard)
              TextButton(
                key: const Key('editor.delete'),
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                onPressed: _busy ? null : _delete,
                child: Text(l10n.actionDelete),
              ),
            const Spacer(),
            FilledButton(
              key: const Key('editor.save'),
              onPressed: _busy || _datesBad || _name.text.trim().isEmpty ? null : _save,
              child: Text(l10n.actionSave),
            ),
          ]),
        ],
      ),
    );
  }
}
