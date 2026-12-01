import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../logic/file_paths.dart';
import '../models/activity.dart';
import '../models/project.dart';
import '../models/project_items.dart';

const projectFilesBucket = 'project-files';

/// Links a file can carry: activity_id, update_id, snag_id, issue_id, caption.
typedef FileLinks = Map<String, String?>;

abstract interface class ProjectsRepository {
  Future<List<ProjectSummary>> listProjects(String firmId);
  Future<ProjectDetail> getProject(String projectId);
  Future<String> createProject(String firmId, String name, ProjectDetails details, {String? templateId});
  Future<void> updateProject(String projectId, String name, ProjectDetails details);
  Future<void> setProjectStatus(String projectId, ProjectStatus status);
  Future<void> setProjectMembers(String projectId, List<String> userIds);

  Future<String> addPhase(String projectId, String name);
  Future<void> renamePhase(String phaseId, String name);
  Future<String> addActivity(String phaseId, String name, int days, {String? parentId});
  Future<void> updateActivity(String activityId, Map<String, dynamic> patch);
  Future<void> deleteActivity(String activityId);
  Future<void> reorderActivities(String phaseId, List<String> activityIds);
  Future<void> setDependencies(String activityId, List<String> dependsOn);

  /// Returns how many activities moved (the activity plus any dependants pushed later).
  Future<int> reschedule(String activityId, DateTime start, DateTime end);

  /// Returns the id of the progress update (to attach photos to).
  Future<String> logProgress(String activityId, ActivityStatus status, int pct, String note);
  Future<List<ActivityUpdate>> listActivityUpdates(String activityId);

  Future<List<Snag>> listSnags(String projectId);
  Future<String> createSnag(String activityId, String title, {String? room, String? ownerId, DateTime? dueDate});
  Future<void> setSnagStatus(String snagId, SnagStatus status);
  Future<List<Issue>> listIssues(String projectId);
  Future<String> createIssue(String projectId, String title, {String? description, String? activityId, String? ownerId});
  Future<void> setIssueStatus(String issueId, IssueStatus status);
  Future<List<Variation>> listVariations(String projectId);
  Future<String> createVariation(String projectId, String title, int amountPaise, {String? description, String? activityId});
  Future<void> setVariationStatus(String variationId, VariationStatus status);

  Future<List<ProjectFile>> listFiles(String projectId, {FileKind? kind});
  Future<ProjectFile> uploadFile(String firmId, String projectId, Uint8List bytes, String name, String? mime,
      FileKind kind, FileLinks links);
  Future<void> deleteFile(String fileId);

  /// A link to view or download a stored file, valid for one hour.
  Future<String> signedUrl(String path);

  Future<List<ProjectComment>> listComments(String projectId);
  /// [clientVisible] shows a firm comment in the client portal; a client's own comments are always visible.
  Future<String> addComment(String projectId, String body, {bool clientVisible = false});

  Future<List<ProjectTemplate>> listTemplates(String firmId);
  Future<String> saveAsTemplate(String projectId, String name, {String? replaceTemplateId});
  Future<void> setDefaultTemplate(String templateId);
  Future<void> deleteTemplate(String templateId);
}

final projectsRepositoryProvider = Provider<ProjectsRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseProjectsRepository(ref.watch(supabaseClientProvider));
});

class SupabaseProjectsRepository implements ProjectsRepository {
  SupabaseProjectsRepository(this._client);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<List<ProjectSummary>> listProjects(String firmId) => guarded(() async {
        final rows = await _client.rpc('list_projects', params: {'p_firm_id': firmId}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) ProjectSummary.fromJson(r)];
      });

  @override
  Future<ProjectDetail> getProject(String projectId) => guarded(() async =>
      ProjectDetail.fromJson(await _client.rpc('get_project', params: {'p_project_id': projectId}) as Map<String, dynamic>));

  @override
  Future<String> createProject(String firmId, String name, ProjectDetails details, {String? templateId}) =>
      _rpc<String>('create_project',
          {'p_firm_id': firmId, 'p_name': name, 'p_details': details.toJson(), 'p_template_id': templateId});

  @override
  Future<void> updateProject(String projectId, String name, ProjectDetails details) =>
      _rpc<void>('update_project', {'p_project_id': projectId, 'p_name': name, 'p_details': details.toJson()});

  @override
  Future<void> setProjectStatus(String projectId, ProjectStatus status) =>
      _rpc<void>('set_project_status', {'p_project_id': projectId, 'p_status': status.db});

  @override
  Future<void> setProjectMembers(String projectId, List<String> userIds) =>
      _rpc<void>('set_project_members', {'p_project_id': projectId, 'p_user_ids': userIds});

  @override
  Future<String> addPhase(String projectId, String name) =>
      _rpc<String>('add_phase', {'p_project_id': projectId, 'p_name': name});

  @override
  Future<void> renamePhase(String phaseId, String name) => _rpc<void>('rename_phase', {'p_phase_id': phaseId, 'p_name': name});

  @override
  Future<String> addActivity(String phaseId, String name, int days, {String? parentId}) => _rpc<String>(
      'add_activity', {'p_phase_id': phaseId, 'p_name': name, 'p_days': days, 'p_parent_id': parentId});

  @override
  Future<void> updateActivity(String activityId, Map<String, dynamic> patch) =>
      _rpc<void>('update_activity', {'p_activity_id': activityId, 'p_patch': patch});

  @override
  Future<void> deleteActivity(String activityId) => _rpc<void>('delete_activity', {'p_activity_id': activityId});

  @override
  Future<void> reorderActivities(String phaseId, List<String> activityIds) =>
      _rpc<void>('reorder_activities', {'p_phase_id': phaseId, 'p_activity_ids': activityIds});

  @override
  Future<void> setDependencies(String activityId, List<String> dependsOn) =>
      _rpc<void>('set_activity_dependencies', {'p_activity_id': activityId, 'p_depends_on': dependsOn});

  @override
  Future<int> reschedule(String activityId, DateTime start, DateTime end) => _rpc<int>(
      'reschedule_activity', {'p_activity_id': activityId, 'p_start': dbDate(start), 'p_end': dbDate(end)});

  @override
  Future<String> logProgress(String activityId, ActivityStatus status, int pct, String note) => _rpc<String>(
      'log_activity_progress',
      {'p_activity_id': activityId, 'p_status': status.db, 'p_progress_pct': pct, 'p_note': note});

  @override
  Future<List<ActivityUpdate>> listActivityUpdates(String activityId) => guarded(() async {
        final rows = await _client
            .from('activity_updates')
            .select()
            .eq('activity_id', activityId)
            .order('created_at', ascending: false);
        return [for (final r in rows) ActivityUpdate.fromJson(r)];
      });

  @override
  Future<List<Snag>> listSnags(String projectId) => guarded(() async {
        final rows = await _client.from('snags').select().eq('project_id', projectId).order('created_at');
        return [for (final r in rows) Snag.fromJson(r)];
      });

  @override
  Future<String> createSnag(String activityId, String title, {String? room, String? ownerId, DateTime? dueDate}) =>
      _rpc<String>('create_snag', {
        'p_activity_id': activityId,
        'p_title': title,
        'p_room': room,
        'p_owner_id': ownerId,
        'p_due_date': dueDate == null ? null : dbDate(dueDate),
      });

  @override
  Future<void> setSnagStatus(String snagId, SnagStatus status) =>
      _rpc<void>('set_snag_status', {'p_snag_id': snagId, 'p_status': status.db});

  @override
  Future<List<Issue>> listIssues(String projectId) => guarded(() async {
        final rows = await _client.from('issues').select().eq('project_id', projectId).order('created_at', ascending: false);
        return [for (final r in rows) Issue.fromJson(r)];
      });

  @override
  Future<String> createIssue(String projectId, String title, {String? description, String? activityId, String? ownerId}) =>
      _rpc<String>('create_issue', {
        'p_project_id': projectId,
        'p_title': title,
        'p_description': description,
        'p_activity_id': activityId,
        'p_owner_id': ownerId,
      });

  @override
  Future<void> setIssueStatus(String issueId, IssueStatus status) =>
      _rpc<void>('set_issue_status', {'p_issue_id': issueId, 'p_status': status.db});

  @override
  Future<List<Variation>> listVariations(String projectId) => guarded(() async {
        final rows = await _client.from('variations').select().eq('project_id', projectId).order('created_at');
        return [for (final r in rows) Variation.fromJson(r)];
      });

  @override
  Future<String> createVariation(String projectId, String title, int amountPaise, {String? description, String? activityId}) =>
      _rpc<String>('create_variation', {
        'p_project_id': projectId,
        'p_title': title,
        'p_description': description,
        'p_amount_paise': amountPaise,
        'p_activity_id': activityId,
      });

  @override
  Future<void> setVariationStatus(String variationId, VariationStatus status) =>
      _rpc<void>('set_variation_status', {'p_variation_id': variationId, 'p_status': status.db});

  @override
  Future<List<ProjectFile>> listFiles(String projectId, {FileKind? kind}) => guarded(() async {
        var q = _client.from('project_files').select().eq('project_id', projectId);
        if (kind != null) q = q.eq('kind', kind.db);
        final rows = await q.order('created_at', ascending: false);
        return [for (final r in rows) ProjectFile.fromJson(r)];
      });

  @override
  Future<ProjectFile> uploadFile(String firmId, String projectId, Uint8List bytes, String name, String? mime,
          FileKind kind, FileLinks links) =>
      guarded(() async {
        final path = projectFilePath(firmId, projectId, _uuid.v4(), name);
        final bucket = _client.storage.from(projectFilesBucket);
        await bucket.uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
        try {
          final id = await _client.rpc('register_project_file', params: {
            'p_project_id': projectId,
            'p_path': path,
            'p_name': name,
            'p_mime': mime,
            'p_size_bytes': bytes.length,
            'p_kind': kind.db,
            'p_links': {for (final e in links.entries) if (e.value != null) e.key: e.value},
          }) as String;
          final row = await _client.from('project_files').select().eq('id', id).single();
          return ProjectFile.fromJson(row);
        } catch (_) {
          await bucket.remove([path]); // don't leave an unregistered object behind
          rethrow;
        }
      });

  @override
  Future<void> deleteFile(String fileId) => guarded(() async {
        final path = await _client.rpc('delete_project_file', params: {'p_file_id': fileId}) as String;
        await _client.storage.from(projectFilesBucket).remove([path]);
      });

  @override
  Future<String> signedUrl(String path) =>
      guarded(() => _client.storage.from(projectFilesBucket).createSignedUrl(path, 3600));

  @override
  Future<List<ProjectComment>> listComments(String projectId) => guarded(() async {
        final rows = await _client.from('project_comments').select().eq('project_id', projectId).order('created_at');
        return [for (final r in rows) ProjectComment.fromJson(r)];
      });

  @override
  Future<String> addComment(String projectId, String body, {bool clientVisible = false}) =>
      _rpc<String>('add_comment', {'p_project_id': projectId, 'p_body': body, 'p_client_visible': clientVisible});

  @override
  Future<List<ProjectTemplate>> listTemplates(String firmId) => guarded(() async {
        final rows = await _client
            .from('project_templates')
            .select('id, name, is_default')
            .eq('firm_id', firmId)
            .order('created_at');
        return [for (final r in rows) ProjectTemplate.fromJson(r)];
      });

  @override
  Future<String> saveAsTemplate(String projectId, String name, {String? replaceTemplateId}) => _rpc<String>(
      'save_project_as_template',
      {'p_project_id': projectId, 'p_name': name, 'p_replace_template_id': replaceTemplateId});

  @override
  Future<void> setDefaultTemplate(String templateId) =>
      _rpc<void>('set_default_template', {'p_template_id': templateId});

  @override
  Future<void> deleteTemplate(String templateId) => _rpc<void>('delete_template', {'p_template_id': templateId});
}
