import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../logic/pickers.dart';
import '../../models/project.dart';
import '../../models/project_items.dart';
import '../../state/projects_providers.dart';
import 'tab_helpers.dart';

String issueStatusLabel(AppLocalizations l10n, IssueStatus s) => switch (s) {
      IssueStatus.open => l10n.issueOpen,
      IssueStatus.inProgress => l10n.activityInProgress,
      IssueStatus.closed => l10n.issueClosed,
    };

class IssuesTab extends ConsumerStatefulWidget {
  const IssuesTab({super.key, required this.project});

  final ProjectDetail project;

  @override
  ConsumerState<IssuesTab> createState() => _IssuesTabState();
}

class _IssuesTabState extends ConsumerState<IssuesTab> {
  IssueStatus _filter = IssueStatus.open;

  ProjectDetail get p => widget.project;

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final title = TextEditingController();
    final description = TextEditingController();
    String? activityId;
    String? owner;
    var photos = <PickedFile>[];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(l10n.issueAdd),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(key: const Key('issue.title'), controller: title, decoration: InputDecoration(labelText: l10n.issueTitle)),
              TextField(
                key: const Key('issue.description'),
                controller: description,
                maxLines: 3,
                decoration: InputDecoration(labelText: l10n.issueDescription),
              ),
              DropdownButtonFormField<String?>(
                key: const Key('issue.activity'),
                initialValue: activityId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.issueActivity),
                items: [
                  DropdownMenuItem(value: null, child: Text(l10n.issueNoActivity)),
                  for (final a in p.allActivities) DropdownMenuItem(value: a.id, child: Text('${a.code} ${a.name}')),
                ],
                onChanged: (v) => set(() => activityId = v),
              ),
              memberDropdown(c, p, owner, (v) => set(() => owner = v), label: l10n.activityOwner, key: const Key('issue.owner')),
              const SizedBox(height: 8),
              PhotoPickerRow(photos: photos, onChanged: (x) => set(() => photos = x)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('issue.save'), onPressed: () => Navigator.pop(c, true), child: Text(l10n.actionSave)),
          ],
        ),
      ),
    );
    if (ok != true || title.text.trim().isEmpty || !mounted) return;
    await runProjectAction(context, ref, p.id, () async {
      final id = await ref.read(projectsRepositoryProvider).createIssue(p.id, title.text.trim(),
          description: description.text.trim().isEmpty ? null : description.text.trim(), activityId: activityId, ownerId: owner);
      await uploadPhotos(ref, p, photos, {'issue_id': id});
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final issues = ref.watch(issuesProvider(p.id));
    final fmt = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    if (issues.hasError) return Center(child: Text(appErrorMessage(l10n, appErrorFrom(issues.error!))));
    if (!issues.hasValue) return const Center(child: CircularProgressIndicator());
    final shown = issues.value!.where((i) => i.status == _filter).toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('issues.add'),
        onPressed: _add,
        icon: const Icon(Icons.report_problem_outlined),
        label: Text(l10n.issueAdd),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Wrap(spacing: 8, children: [
            for (final s in IssueStatus.values)
              ChoiceChip(
                key: Key('issues.filter.${s.db}'),
                label: Text('${issueStatusLabel(l10n, s)} (${issues.value!.where((i) => i.status == s).length})'),
                selected: _filter == s,
                onSelected: (_) => setState(() => _filter = s),
              ),
          ]),
          const SizedBox(height: 8),
          if (shown.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(l10n.issuesEmpty))),
          for (final i in shown)
            Card(
              child: ListTile(
                key: Key('issue.${i.id}'),
                title: Text(i.title),
                subtitle: Text([
                  if (i.description != null) i.description!,
                  if (p.activityById(i.activityId ?? '') case final a?) '${a.code} ${a.name}',
                  if (p.memberById(i.ownerId) case final m?) m.displayName,
                  fmt.format(i.createdAt),
                ].join(' · ')),
                trailing: PopupMenuButton<IssueStatus>(
                  key: Key('issue.status.${i.id}'),
                  initialValue: i.status,
                  onSelected: (s) => runProjectAction(
                      context, ref, p.id, () => ref.read(projectsRepositoryProvider).setIssueStatus(i.id, s)),
                  itemBuilder: (_) => [
                    for (final s in IssueStatus.values) PopupMenuItem(value: s, child: Text(issueStatusLabel(l10n, s))),
                  ],
                  child: Chip(label: Text(issueStatusLabel(l10n, i.status))),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
