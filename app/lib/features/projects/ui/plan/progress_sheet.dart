import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../team/state/team_providers.dart';
import '../../data/projects_repository.dart';
import '../../logic/pickers.dart';
import '../../models/activity.dart';
import '../../models/project.dart';
import '../../models/project_items.dart';
import '../../state/projects_providers.dart';
import '../project_labels.dart';

/// Log status, %, a note and photos for one activity. Pops `true` after saving.
class ProgressSheet extends ConsumerStatefulWidget {
  const ProgressSheet({super.key, required this.project, required this.activity});

  final ProjectDetail project;
  final Activity activity;

  @override
  ConsumerState<ProgressSheet> createState() => _ProgressSheetState();
}

class _ProgressSheetState extends ConsumerState<ProgressSheet> {
  late ActivityStatus _status = widget.activity.status;
  late double _pct = widget.activity.progressPct.toDouble();
  final _note = TextEditingController();
  final List<PickedFile> _photos = [];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  List<ActivityStatus> get _choices => [
        ActivityStatus.notStarted,
        ActivityStatus.inProgress,
        ActivityStatus.onHold,
        ActivityStatus.done,
        if (widget.activity.optional && widget.project.canManage) ActivityStatus.skipped,
      ];

  Future<void> _addPhotos() async {
    final picked = await ref.read(pickersProvider).photos(max: 10 - _photos.length);
    if (mounted) setState(() => _photos.addAll(picked));
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(projectsRepositoryProvider);
    try {
      final pct = _status == ActivityStatus.done ? 100 : _pct.round();
      final updateId = await repo.logProgress(widget.activity.id, _status, pct, _note.text.trim());
      for (final p in _photos) {
        await repo.uploadFile(widget.project.firmId, widget.project.id, p.bytes, p.name, p.mime, FileKind.photo,
            {'activity_id': widget.activity.id, 'update_id': updateId});
      }
      ref.invalidate(activityUpdatesProvider(widget.activity.id));
      if (mounted) Navigator.of(context).maybePop(true);
    } catch (e) {
      if (mounted) setState(() => _error = appErrorMessage(l10n, appErrorFrom(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final a = widget.activity;
    final updates = ref.watch(activityUpdatesProvider(a.id)).value ?? const <ActivityUpdate>[];
    final when = DateFormat('d MMM, h:mm a', Localizations.localeOf(context).toLanguageTag());

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${a.code}  ${a.name}', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final s in _choices)
              ChoiceChip(
                key: Key('progress.status.${s.db}'),
                label: Text(activityStatusLabel(l10n, s)),
                selected: _status == s,
                onSelected: (_) => setState(() => _status = s),
              ),
          ]),
          if (_status == ActivityStatus.inProgress || _status == ActivityStatus.onHold) ...[
            const SizedBox(height: 8),
            Text(l10n.progressPercent(_pct.round())),
            Slider(
              key: const Key('progress.pct'),
              value: _pct,
              max: 100,
              divisions: 10,
              label: '${_pct.round()}%',
              onChanged: (v) => setState(() => _pct = v),
            ),
          ],
          TextField(
            key: const Key('progress.note'),
            controller: _note,
            maxLines: 2,
            decoration: InputDecoration(labelText: l10n.progressNote),
          ),
          const SizedBox(height: 8),
          Row(children: [
            OutlinedButton.icon(
              key: const Key('progress.photos'),
              onPressed: _busy || _photos.length >= 10 ? null : _addPhotos,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(l10n.progressAddPhotos),
            ),
            const SizedBox(width: 12),
            if (_photos.isNotEmpty) Text(l10n.progressPhotosChosen(_photos.length)),
          ]),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, key: const Key('progress.error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 12),
          Row(children: [
            TextButton(key: const Key('progress.cancel'), onPressed: () => Navigator.of(context).maybePop(false), child: Text(l10n.actionCancel)),
            if (ref.watch(myPermissionProvider('materials.request')).value ?? false)
              TextButton.icon(
                key: const Key('progress.orderMaterial'),
                onPressed: () {
                  final router = GoRouter.of(context);
                  Navigator.of(context).pop(false);
                  router.go('/materials/requests/new?project=${widget.project.id}&activity=${widget.activity.id}');
                },
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(l10n.progressOrderMaterial),
              ),
            const Spacer(),
            FilledButton(key: const Key('progress.save'), onPressed: _busy ? null : _save, child: Text(l10n.actionSave)),
          ]),
          if (updates.isNotEmpty) ...[
            const Divider(height: 24),
            Text(l10n.progressLog, style: Theme.of(context).textTheme.titleSmall),
            for (final u in updates.take(10))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Text('${u.progressPct}%'),
                title: Text(u.note ?? activityStatusLabel(l10n, u.status)),
                subtitle: Text([
                  when.format(u.createdAt),
                  if (widget.project.memberById(u.authorId) case final m?) m.displayName,
                ].join(' · ')),
              ),
          ],
        ],
      ),
    );
  }
}
