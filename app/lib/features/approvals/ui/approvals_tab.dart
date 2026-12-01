import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/models/project.dart';
import '../../team/state/team_providers.dart';
import '../data/approvals_repository.dart';
import '../models/approval.dart';
import '../state/approvals_providers.dart';
import 'approval_labels.dart';

/// A project's design approval items, most urgent first, with "New item".
class ApprovalsTab extends ConsumerWidget {
  const ApprovalsTab({super.key, required this.project});

  final ProjectDetail project;

  Future<void> _new(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final router = GoRouter.of(context);
    final title = TextEditingController();
    final room = TextEditingController();
    var category = ApprovalCategory.laminate;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(l10n.approvalNew),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(key: const Key('newItem.title'), controller: title, decoration: InputDecoration(labelText: l10n.approvalTitle)),
              TextField(key: const Key('newItem.room'), controller: room, decoration: InputDecoration(labelText: l10n.approvalRoom)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in ApprovalCategory.values)
                  ChoiceChip(
                    label: Text(approvalCategoryLabel(l10n, c)),
                    selected: category == c,
                    onSelected: (_) => set(() => category = c),
                  ),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('newItem.save'), onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.actionAdd)),
          ],
        ),
      ),
    );
    if (ok != true || title.text.trim().isEmpty || !context.mounted) return;
    final id = await runMaterialsAction(
      context,
      () => ref.read(approvalsRepositoryProvider).upsertApprovalItem(project.id, {
        'title': title.text.trim(),
        'room': room.text.trim(),
        'category': category.db,
      }),
      after: () => refreshApprovals(ref),
    );
    if (id != null) router.go('/approvals/$id');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final canAuthor = ref.watch(myPermissionProvider('design.approvals')).value ?? false;
    final day = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());
    return asyncBody(
      context,
      ref.watch(approvalItemsProvider(project.id)),
      (items) => ListView(padding: const EdgeInsets.all(16), children: [
        if (canAuthor)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const Key('approvals.new'),
              onPressed: () => _new(context, ref),
              icon: const Icon(Icons.add),
              label: Text(l10n.approvalNew),
            ),
          ),
        if (items.isEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text(l10n.approvalsNone)),
        for (final i in items)
          Card(
            child: ListTile(
              key: Key('approvals.row.${i.id}'),
              leading: Icon(i.locked ? Icons.lock : Icons.palette_outlined),
              title: Text(i.title),
              subtitle: Text([
                if (i.room != null) i.room!,
                approvalCategoryLabel(l10n, i.category),
                approvalStatusLabel(l10n, i.status),
                'R${i.revision}',
              ].join(' · ')),
              trailing: i.dueDate == null
                  ? null
                  : Text(day.format(i.dueDate!), style: i.overdue ? TextStyle(color: theme.colorScheme.error) : null),
              onTap: () => context.go('/approvals/${i.id}'),
            ),
          ),
      ]),
      onRetry: () => ref.invalidate(approvalItemsProvider(project.id)),
    );
  }
}
