import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/money/money.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../models/project.dart';
import '../../models/project_items.dart';
import '../../state/projects_providers.dart';
import 'tab_helpers.dart';

String variationStatusLabel(AppLocalizations l10n, VariationStatus s) => switch (s) {
      VariationStatus.draft => l10n.variationDraft,
      VariationStatus.approved => l10n.variationApproved,
      VariationStatus.rejected => l10n.variationRejected,
    };

/// Client changes with an amount (negative for reductions). Managers add, approve and reject.
class VariationsTab extends ConsumerWidget {
  const VariationsTab({super.key, required this.project});

  final ProjectDetail project;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final title = TextEditingController();
    final description = TextEditingController();
    final amount = TextEditingController();
    var reduction = false;
    String? activityId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(l10n.variationAdd),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(key: const Key('variation.title'), controller: title, decoration: InputDecoration(labelText: l10n.issueTitle)),
              TextField(
                key: const Key('variation.description'),
                controller: description,
                decoration: InputDecoration(labelText: l10n.issueDescription),
              ),
              TextField(
                key: const Key('variation.amount'),
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.variationAmount, prefixText: '₹ '),
              ),
              SwitchListTile(
                key: const Key('variation.reduction'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.variationReduction),
                value: reduction,
                onChanged: (v) => set(() => reduction = v),
              ),
              DropdownButtonFormField<String?>(
                initialValue: activityId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.issueActivity),
                items: [
                  DropdownMenuItem(value: null, child: Text(l10n.issueNoActivity)),
                  for (final a in project.allActivities) DropdownMenuItem(value: a.id, child: Text('${a.code} ${a.name}')),
                ],
                onChanged: (v) => set(() => activityId = v),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l10n.actionCancel)),
            FilledButton(key: const Key('variation.save'), onPressed: () => Navigator.pop(c, true), child: Text(l10n.actionSave)),
          ],
        ),
      ),
    );
    final paise = rupeesToPaise(amount.text);
    if (ok != true || title.text.trim().isEmpty || paise == null || !context.mounted) {
      if (ok == true && paise == null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.errorInvalidInput)));
      }
      return;
    }
    await runProjectAction(
        context,
        ref,
        project.id,
        () => ref.read(projectsRepositoryProvider).createVariation(project.id, title.text.trim(), reduction ? -paise : paise,
            description: description.text.trim().isEmpty ? null : description.text.trim(), activityId: activityId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final variations = ref.watch(variationsProvider(project.id));
    if (variations.hasError) return Center(child: Text(appErrorMessage(l10n, appErrorFrom(variations.error!))));
    if (!variations.hasValue) return const Center(child: CircularProgressIndicator());
    final list = variations.value!;
    final approved = list.where((v) => v.status == VariationStatus.approved).fold<int>(0, (s, v) => s + v.amountPaise);

    return Scaffold(
      floatingActionButton: project.canManage
          ? FloatingActionButton.extended(
              key: const Key('variation.add'),
              onPressed: () => _add(context, ref),
              icon: const Icon(Icons.add),
              label: Text(l10n.variationAdd),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Text(l10n.variationsApprovedTotal(formatInr(approved)),
              key: const Key('variations.total'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (list.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(l10n.variationsEmpty))),
          for (final v in list)
            Card(
              child: ListTile(
                key: Key('variation.${v.id}'),
                title: Text(v.title),
                subtitle: Text([variationStatusLabel(l10n, v.status), if (v.description != null) v.description!].join(' · ')),
                trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
                  Text(formatInr(v.amountPaise), style: Theme.of(context).textTheme.titleSmall),
                  if (project.canManage && v.status == VariationStatus.draft) ...[
                    IconButton(
                      key: Key('variation.approve.${v.id}'),
                      tooltip: l10n.variationApprove,
                      icon: const Icon(Icons.check_circle_outline),
                      onPressed: () => runProjectAction(context, ref, project.id,
                          () => ref.read(projectsRepositoryProvider).setVariationStatus(v.id, VariationStatus.approved)),
                    ),
                    IconButton(
                      key: Key('variation.reject.${v.id}'),
                      tooltip: l10n.variationReject,
                      icon: const Icon(Icons.cancel_outlined),
                      onPressed: () => runProjectAction(context, ref, project.id,
                          () => ref.read(projectsRepositoryProvider).setVariationStatus(v.id, VariationStatus.rejected)),
                    ),
                  ],
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
