/// Storage path for a project file: `{firmId}/projects/{projectId}/{fileId}.{ext}`.
/// Storage policies rely on this layout.
String projectFilePath(String firmId, String projectId, String fileId, String fileName) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot > 0 && dot < fileName.length - 1 ? fileName.substring(dot + 1).toLowerCase() : 'bin';
  return '$firmId/projects/$projectId/$fileId.$ext';
}

/// Largest file accepted by the `project-files` bucket.
const maxProjectFileBytes = 20 * 1024 * 1024;
