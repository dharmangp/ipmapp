import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/projects_repository.dart';
import '../models/project.dart';
import '../models/project_items.dart';

final projectsListProvider = FutureProvider.family<List<ProjectSummary>, String>(
    (ref, firmId) => ref.watch(projectsRepositoryProvider).listProjects(firmId));

final projectDetailProvider = FutureProvider.family<ProjectDetail, String>(
    (ref, projectId) => ref.watch(projectsRepositoryProvider).getProject(projectId));

final snagsProvider =
    FutureProvider.family<List<Snag>, String>((ref, projectId) => ref.watch(projectsRepositoryProvider).listSnags(projectId));

final issuesProvider = FutureProvider.family<List<Issue>, String>(
    (ref, projectId) => ref.watch(projectsRepositoryProvider).listIssues(projectId));

final variationsProvider = FutureProvider.family<List<Variation>, String>(
    (ref, projectId) => ref.watch(projectsRepositoryProvider).listVariations(projectId));

final filesProvider = FutureProvider.family<List<ProjectFile>, (String, FileKind?)>(
    (ref, key) => ref.watch(projectsRepositoryProvider).listFiles(key.$1, kind: key.$2));

final commentsProvider = FutureProvider.family<List<ProjectComment>, String>(
    (ref, projectId) => ref.watch(projectsRepositoryProvider).listComments(projectId));

final activityUpdatesProvider = FutureProvider.family<List<ActivityUpdate>, String>(
    (ref, activityId) => ref.watch(projectsRepositoryProvider).listActivityUpdates(activityId));

final templatesProvider = FutureProvider.family<List<ProjectTemplate>, String>(
    (ref, firmId) => ref.watch(projectsRepositoryProvider).listTemplates(firmId));

/// Refreshes everything shown for one project after a change.
void refreshProject(WidgetRef ref, String projectId) {
  ref.invalidate(projectDetailProvider(projectId));
  ref.invalidate(snagsProvider(projectId));
  ref.invalidate(issuesProvider(projectId));
  ref.invalidate(variationsProvider(projectId));
  ref.invalidate(commentsProvider(projectId));
  ref.invalidate(filesProvider);
  ref.invalidate(projectsListProvider);
}
