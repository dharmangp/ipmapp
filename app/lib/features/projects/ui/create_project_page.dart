import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../firm/state/session_controller.dart';
import '../data/projects_repository.dart';
import '../state/projects_providers.dart';
import 'project_form.dart';

class CreateProjectPage extends ConsumerStatefulWidget {
  const CreateProjectPage({super.key});

  @override
  ConsumerState<CreateProjectPage> createState() => _CreateProjectPageState();
}

class _CreateProjectPageState extends ConsumerState<CreateProjectPage> {
  String? _templateId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firm = ref.watch(sessionControllerProvider).activeFirm;
    if (firm == null) return const SizedBox.shrink();
    final templates = ref.watch(templatesProvider(firm.id)).value ?? const [];
    _templateId ??= templates.where((t) => t.isDefault).firstOrNull?.id;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text(l10n.projectsNew, style: Theme.of(context).textTheme.headlineSmall)),
                TextButton.icon(
                  key: const Key('cp.ai'),
                  onPressed: () => context.go('/projects/new/ai'),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text(l10n.aiSetupStart),
                ),
              ]),
              const SizedBox(height: 16),
              ProjectForm(
                submitLabel: l10n.projectsCreate,
                extra: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<String>(
                    key: const Key('cp.template'),
                    initialValue: templates.any((t) => t.id == _templateId) ? _templateId : null,
                    decoration: InputDecoration(labelText: l10n.projectTemplate),
                    items: [for (final t in templates) DropdownMenuItem(value: t.id, child: Text(t.name))],
                    onChanged: (v) => setState(() => _templateId = v),
                  ),
                ),
                onSubmit: (name, details) async {
                  final id = await ref
                      .read(projectsRepositoryProvider)
                      .createProject(firm.id, name, details, templateId: _templateId);
                  ref.invalidate(projectsListProvider(firm.id));
                  if (context.mounted) context.go('/projects/$id?tab=plan');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
