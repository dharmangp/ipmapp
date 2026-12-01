import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../models/activity.dart';
import '../../models/project.dart';
import '../../state/projects_providers.dart';
import 'activity_editor_sheet.dart';
import 'checklist_view.dart';
import 'gantt_view.dart';

/// The plan tab: checklist (progress) or, for managers, edit mode.
class PlanTab extends ConsumerStatefulWidget {
  const PlanTab({super.key, required this.project, this.onOpenSnags});

  final ProjectDetail project;
  final VoidCallback? onOpenSnags;

  @override
  ConsumerState<PlanTab> createState() => _PlanTabState();
}

class _PlanTabState extends ConsumerState<PlanTab> {
  static const _viewKey = 'plan_view';

  bool _editing = false;

  /// null until chosen: then the default depends on width (timeline at ≥ 1024 px).
  bool? _timeline;

  @override
  void initState() {
    super.initState();
    () async {
      try {
        final v = await SharedPreferencesAsync().getString(_viewKey);
        if (v != null && mounted) setState(() => _timeline = v == 'timeline');
      } catch (_) {
        // Preference storage unavailable (tests, private mode): keep the default.
      }
    }();
  }

  void _setView(bool timeline) {
    setState(() => _timeline = timeline);
    SharedPreferencesAsync().setString(_viewKey, timeline ? 'timeline' : 'checklist').ignore();
  }

  ProjectDetail get p => widget.project;

  Future<void> _sheet(Widget child) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(child: SingleChildScrollView(child: child)),
    );
    if (changed == true) refreshProject(ref, p.id);
  }

  Future<void> _edit(Activity a) => _sheet(ActivityEditorSheet(project: p, activity: a));

  Future<void> _guard(Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      refreshProject(ref, p.id);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(appErrorMessage(l10n, appErrorFrom(e)))));
    }
  }

  Future<void> _addActivity() async {
    final l10n = AppLocalizations.of(context);
    final name = TextEditingController();
    final days = TextEditingController(text: '1');
    var phaseId = p.phases.isEmpty ? null : p.phases.last.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(l10n.planAddActivity),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                key: const Key('addActivity.phase'),
                initialValue: phaseId,
                decoration: InputDecoration(labelText: l10n.planPhase),
                items: [for (final ph in p.phases) DropdownMenuItem(value: ph.id, child: Text(ph.name))],
                onChanged: (v) => set(() => phaseId = v),
              ),
              TextField(
                key: const Key('addActivity.name'),
                controller: name,
                decoration: InputDecoration(labelText: l10n.activityName),
              ),
              TextField(
                key: const Key('addActivity.days'),
                controller: days,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.activityDays),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l10n.actionCancel)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l10n.actionAdd)),
          ],
        ),
      ),
    );
    final d = int.tryParse(days.text.trim()) ?? 0;
    if (ok == true && phaseId != null && name.text.trim().isNotEmpty && d >= 1) {
      await _guard(() => ref.read(projectsRepositoryProvider).addActivity(phaseId!, name.text.trim(), d));
    }
  }

  Future<String?> _askText(String title, String label) async {
    final l10n = AppLocalizations.of(context);
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const Key('ask.text'),
          controller: c,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.actionSave)),
        ],
      ),
    );
    return ok == true && c.text.trim().isNotEmpty ? c.text.trim() : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final timeline = _timeline ?? MediaQuery.sizeOf(context).width >= 1024;
    final viewToggle = SegmentedButton<bool>(
      key: const Key('plan.view'),
      segments: [
        ButtonSegment(value: false, icon: const Icon(Icons.checklist), label: Text(l10n.planViewChecklist)),
        ButtonSegment(value: true, icon: const Icon(Icons.view_timeline_outlined), label: Text(l10n.planViewTimeline)),
      ],
      selected: {timeline},
      onSelectionChanged: (s) => _setView(s.first),
    );
    final toolbar = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          viewToggle,
          ActionChip(
            key: const Key('plan.dpr'),
            avatar: const Icon(Icons.assignment_outlined, size: 18),
            label: Text(l10n.planTodaysDpr),
            onPressed: () => context.go('/dpr?project=${p.id}'),
          ),
          ActionChip(
            key: const Key('plan.transport'),
            avatar: const Icon(Icons.local_shipping_outlined, size: 18),
            label: Text(l10n.planRequestTransport),
            onPressed: () => context.go('/transport/new?project=${p.id}'),
          ),
          if (p.canManage && !timeline)
            FilterChip(
              key: const Key('plan.edit'),
              avatar: const Icon(Icons.edit_outlined, size: 18),
              label: Text(l10n.planEditMode),
              selected: _editing,
              onSelected: (v) => setState(() => _editing = v),
            ),
          if (p.canManage && _editing && !timeline) ...[
            OutlinedButton.icon(
              key: const Key('plan.addActivity'),
              onPressed: _addActivity,
              icon: const Icon(Icons.add),
              label: Text(l10n.planAddActivity),
            ),
            OutlinedButton.icon(
              key: const Key('plan.addPhase'),
              onPressed: () async {
                final name = await _askText(l10n.planAddPhase, l10n.planPhase);
                if (name != null) await _guard(() => ref.read(projectsRepositoryProvider).addPhase(p.id, name));
              },
              icon: const Icon(Icons.playlist_add),
              label: Text(l10n.planAddPhase),
            ),
            OutlinedButton.icon(
              key: const Key('plan.saveTemplate'),
              onPressed: () async {
                final name = await _askText(l10n.planSaveTemplate, l10n.templateName);
                if (name == null) return;
                await _guard(() async {
                  await ref.read(projectsRepositoryProvider).saveAsTemplate(p.id, name);
                  ref.invalidate(templatesProvider(p.firmId));
                });
              },
              icon: const Icon(Icons.copy_all_outlined),
              label: Text(l10n.planSaveTemplate),
            ),
          ],
        ],
      ),
    );

    if (timeline) {
      return Column(
        children: [
          toolbar,
          Expanded(child: GanttView(project: p)),
        ],
      );
    }
    return ChecklistView(
      project: p,
      header: toolbar,
      onOpenSnags: widget.onOpenSnags,
      onEditActivity: _editing && p.canManage ? _edit : null,
    );
  }
}
