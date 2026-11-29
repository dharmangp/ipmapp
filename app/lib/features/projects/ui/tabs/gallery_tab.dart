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

final _signedUrlProvider = FutureProvider.family<String, String>(
    (ref, path) => ref.watch(projectsRepositoryProvider).signedUrl(path));

/// All project photos, newest first.
class GalleryTab extends ConsumerWidget {
  const GalleryTab({super.key, required this.project});

  final ProjectDetail project;

  Future<void> _view(BuildContext context, WidgetRef ref, ProjectFile f) async {
    final fmt = DateFormat('d MMM y, h:mm a', Localizations.localeOf(context).toLanguageTag());
    await showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: _Thumb(path: f.path, fit: BoxFit.contain)),
          ListTile(
            title: Text(f.caption ?? f.name),
            subtitle: Text([
              fmt.format(f.createdAt),
              if (project.memberById(f.uploadedBy) case final m?) m.displayName,
              if (project.activityById(f.activityId ?? '') case final a?) '${a.code} ${a.name}',
            ].join(' · ')),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final photos = ref.watch(filesProvider((project.id, FileKind.photo)));
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('gallery.add'),
        onPressed: () async {
          final picked = await ref.read(pickersProvider).photos();
          if (picked.isEmpty || !context.mounted) return;
          await runProjectAction(context, ref, project.id, () => uploadPhotos(ref, project, picked, const {}));
        },
        icon: const Icon(Icons.add_a_photo_outlined),
        label: Text(l10n.progressAddPhotos),
      ),
      body: switch (photos) {
        AsyncValue(:final error?) => Center(child: Text(appErrorMessage(l10n, appErrorFrom(error)))),
        AsyncValue(:final value?) when value.isEmpty => Center(child: Text(l10n.galleryEmpty)),
        AsyncValue(:final value?) => GridView.extent(
            padding: const EdgeInsets.all(8),
            maxCrossAxisExtent: 180,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final f in value)
                InkWell(
                  key: Key('gallery.${f.id}'),
                  onTap: () => _view(context, ref, f),
                  child: ClipRRect(borderRadius: BorderRadius.circular(8), child: _Thumb(path: f.path)),
                ),
            ],
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Thumb extends ConsumerWidget {
  const _Thumb({required this.path, this.fit = BoxFit.cover});

  final String path;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(_signedUrlProvider(path)).value;
    if (url == null) return const ColoredBox(color: Color(0x11000000));
    return Image.network(url, fit: fit, errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined));
  }
}
