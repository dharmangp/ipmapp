import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/projects_repository.dart';
import '../../logic/pickers.dart';
import '../../models/project.dart';
import '../../models/project_items.dart';
import '../../state/projects_providers.dart';

/// Runs a change, refreshes the project, and shows any error as a snackbar. Returns true on success.
Future<bool> runProjectAction(BuildContext context, WidgetRef ref, String projectId, Future<void> Function() action) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    refreshProject(ref, projectId);
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(appErrorMessage(l10n, appErrorFrom(e)))));
    return false;
  }
}

/// Uploads picked photos to the project, linked as given (snag_id, issue_id, activity_id…).
Future<void> uploadPhotos(WidgetRef ref, ProjectDetail project, List<PickedFile> photos, FileLinks links) async {
  final repo = ref.read(projectsRepositoryProvider);
  for (final p in photos) {
    await repo.uploadFile(project.firmId, project.id, p.bytes, p.name, p.mime, FileKind.photo, links);
  }
}

/// Small row with "Add photos" and a count, for create dialogs.
class PhotoPickerRow extends ConsumerWidget {
  const PhotoPickerRow({super.key, required this.photos, required this.onChanged});

  final List<PickedFile> photos;
  final ValueChanged<List<PickedFile>> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Row(children: [
      OutlinedButton.icon(
        onPressed: () async {
          final picked = await ref.read(pickersProvider).photos(max: 10 - photos.length);
          onChanged([...photos, ...picked]);
        },
        icon: const Icon(Icons.add_a_photo_outlined),
        label: Text(l10n.progressAddPhotos),
      ),
      const SizedBox(width: 8),
      if (photos.isNotEmpty) Text(l10n.progressPhotosChosen(photos.length)),
    ]);
  }
}

/// Dropdown of project members (optional).
Widget memberDropdown(BuildContext context, ProjectDetail project, String? value, ValueChanged<String?> onChanged,
    {required String label, Key? key}) {
  final l10n = AppLocalizations.of(context);
  return DropdownButtonFormField<String?>(
    key: key,
    initialValue: project.members.any((m) => m.userId == value) ? value : null,
    decoration: InputDecoration(labelText: label),
    items: [
      DropdownMenuItem(value: null, child: Text(l10n.activityNoOwner)),
      for (final m in project.members) DropdownMenuItem(value: m.userId, child: Text(m.displayName)),
    ],
    onChanged: onChanged,
  );
}
