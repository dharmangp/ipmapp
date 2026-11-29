import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../logic/file_paths.dart';
import '../../logic/pickers.dart';
import '../../models/project.dart';
import '../../models/project_items.dart';
import '../../state/projects_providers.dart';
import 'tab_helpers.dart';

String fileSizeLabel(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).toStringAsFixed(0)} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

/// Drawings, quotations and other documents. Uploads are capped at 20 MB.
class FilesTab extends ConsumerWidget {
  const FilesTab({super.key, required this.project});

  final ProjectDetail project;

  Future<void> _upload(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final doc = await ref.read(pickersProvider).document();
    if (doc == null || !context.mounted) return;
    if (doc.bytes.length > maxProjectFileBytes) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.errorFileTooLarge)));
      return;
    }
    await runProjectAction(
        context,
        ref,
        project.id,
        () => ref
            .read(projectsRepositoryProvider)
            .uploadFile(project.firmId, project.id, doc.bytes, doc.name, doc.mime, FileKind.document, const {}));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final files = ref.watch(filesProvider((project.id, FileKind.document)));
    final fmt = DateFormat('d MMM y', Localizations.localeOf(context).toLanguageTag());

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('files.upload'),
        onPressed: () => _upload(context, ref),
        icon: const Icon(Icons.upload_file),
        label: Text(l10n.filesUpload),
      ),
      body: switch (files) {
        AsyncValue(:final error?) => Center(child: Text(appErrorMessage(l10n, appErrorFrom(error)))),
        AsyncValue(:final value?) when value.isEmpty => Center(child: Text(l10n.filesEmpty)),
        AsyncValue(:final value?) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              for (final f in value)
                Card(
                  child: ListTile(
                    key: Key('file.${f.id}'),
                    leading: const Icon(Icons.description_outlined),
                    title: Text(f.name),
                    subtitle: Text([
                      fileSizeLabel(f.sizeBytes),
                      if (project.memberById(f.uploadedBy) case final m?) m.displayName,
                      fmt.format(f.createdAt),
                    ].join(' · ')),
                    onTap: () async {
                      final url = await ref.read(projectsRepositoryProvider).signedUrl(f.path);
                      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                    },
                    trailing: IconButton(
                      key: Key('file.delete.${f.id}'),
                      tooltip: l10n.actionDelete,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => runProjectAction(
                          context, ref, project.id, () => ref.read(projectsRepositoryProvider).deleteFile(f.id)),
                    ),
                  ),
                ),
            ],
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
