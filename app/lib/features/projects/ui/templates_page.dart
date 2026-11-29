import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../data/projects_repository.dart';
import '../state/projects_providers.dart';

/// The firm's project templates. Admins choose the default and delete templates. Row keys: `template.<id>`.
class TemplatesPage extends ConsumerWidget {
  const TemplatesPage({super.key});

  Future<void> _act(BuildContext context, WidgetRef ref, String firmId, Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      ref.invalidate(templatesProvider(firmId));
    } catch (e) {
      final code = appErrorFrom(e);
      messenger.showSnackBar(SnackBar(
          content: Text(code == AppErrorCode.invalidInput ? l10n.templateKeepOne : appErrorMessage(l10n, code))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final firm = ref.watch(sessionControllerProvider).activeFirm;
    if (firm == null) return const SizedBox.shrink();
    final templates = ref.watch(templatesProvider(firm.id));
    final repo = ref.read(projectsRepositoryProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(l10n.templatesTitle, style: Theme.of(context).textTheme.headlineSmall),
        Text(l10n.templatesBody, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        if (templates.hasError)
          Text(appErrorMessage(l10n, appErrorFrom(templates.error!)))
        else if (!templates.hasValue)
          const Center(child: CircularProgressIndicator())
        else
          for (final t in templates.value!)
            Card(
              key: Key('template.${t.id}'),
              child: ListTile(
                leading: Icon(t.isDefault ? Icons.star : Icons.star_border),
                title: Text(t.name),
                subtitle: t.isDefault ? Text(l10n.templateDefault) : null,
                trailing: firm.isAdmin
                    ? Wrap(spacing: 4, children: [
                        if (!t.isDefault)
                          TextButton(
                            key: Key('template.makeDefault.${t.id}'),
                            onPressed: () => _act(context, ref, firm.id, () => repo.setDefaultTemplate(t.id)),
                            child: Text(l10n.templateMakeDefault),
                          ),
                        IconButton(
                          key: Key('template.delete.${t.id}'),
                          tooltip: l10n.actionDelete,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _act(context, ref, firm.id, () => repo.deleteTemplate(t.id)),
                        ),
                      ])
                    : null,
              ),
            ),
      ],
    );
  }
}
