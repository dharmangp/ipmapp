import 'dart:typed_data';

import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/models/activity.dart';
import 'package:ipmapp/features/projects/models/project.dart';
import 'package:ipmapp/features/projects/models/project_items.dart';

Activity fakeActivity(String id, String code,
        {String phaseId = 'ph1',
        String? parentId,
        DateTime? start,
        int days = 2,
        ActivityStatus status = ActivityStatus.notStarted,
        ActivityKind kind = ActivityKind.standard,
        bool optional = false,
        int pct = 0,
        List<String> dependsOn = const [],
        String? ownerId}) {
  final s = start ?? DateTime(2026, 12, 1);
  return Activity(
    id: id,
    phaseId: phaseId,
    parentId: parentId,
    code: code,
    name: 'Activity $code',
    position: int.tryParse(code) ?? 99,
    kind: kind,
    optional: optional,
    status: status,
    progressPct: pct,
    ownerId: ownerId,
    plannedStart: s,
    plannedEnd: s.add(Duration(days: days - 1)),
    actualStart: null,
    actualEnd: null,
    rooms: const [],
    notes: null,
    dependsOn: dependsOn,
  );
}

ProjectSummary fakeSummary(String id, String name,
        {ProjectStatus status = ProjectStatus.active, Health health = Health.green, int pct = 10}) =>
    ProjectSummary(
      id: id,
      name: name,
      status: status,
      type: ProjectType.residential,
      clientName: 'Client of $name',
      startDate: DateTime(2026, 12, 1),
      targetDate: DateTime(2027, 2, 1),
      pctComplete: pct,
      health: health,
      openIssues: 0,
      openSnags: 0,
    );

ProjectDetail fakeDetail(
        {List<Phase>? phases, bool canManage = true, bool canViewMoney = true, ProjectStatus status = ProjectStatus.active}) =>
    ProjectDetail(
      canViewMoney: canViewMoney,
      id: 'p1',
      firmId: 'f1',
      name: 'Sharma Residence',
      status: status,
      details: ProjectDetails(clientName: 'Mr Sharma', startDate: DateTime(2026, 12, 1)),
      pctComplete: 25,
      health: Health.amber,
      canManage: canManage,
      members: const [
        ProjectMember(userId: 'u1', fullName: 'Asha Admin', roles: [AppRole.admin]),
        ProjectMember(userId: 'u2', fullName: 'Sunil Site', roles: [AppRole.siteEngineer]),
      ],
      phases: phases ??
          [
            Phase(id: 'ph1', name: 'Site prep & MEP rough-ins', position: 1, activities: [
              fakeActivity('a1', '1', status: ActivityStatus.done, pct: 100),
              fakeActivity('a3', '3', start: DateTime(2026, 12, 3), days: 4, dependsOn: const ['a1']),
            ]),
            Phase(id: 'ph2', name: 'Ceiling, walls & flooring', position: 2, activities: [
              fakeActivity('a4', '4', phaseId: 'ph2', start: DateTime(2026, 12, 20)),
              fakeActivity('a11', '11', phaseId: 'ph2', start: DateTime(2026, 12, 22), optional: true),
            ]),
          ],
    );

/// Records calls; return values and errors are set per test.
class FakeProjectsRepository implements ProjectsRepository {
  final calls = <String, List<List<Object?>>>{};
  final throwOn = <String, Object>{};
  List<ProjectSummary> projects = [];
  ProjectDetail detail = fakeDetail();
  List<Snag> snags = [];
  List<Issue> issues = [];
  List<Variation> variations = [];
  List<ProjectFile> files = [];
  List<ProjectComment> comments = [];
  List<ProjectTemplate> templates = const [ProjectTemplate(id: 't1', name: 'Interior – full scope', isDefault: true)];
  int rescheduleResult = 1;

  Future<T> _call<T>(String name, List<Object?> args, T result) async {
    calls.putIfAbsent(name, () => []).add(args);
    final e = throwOn.remove(name);
    if (e != null) throw e;
    return result;
  }

  int count(String name) => calls[name]?.length ?? 0;

  @override
  Future<List<ProjectSummary>> listProjects(String firmId) async => projects;
  @override
  Future<ProjectDetail> getProject(String projectId) async => detail;
  @override
  Future<String> createProject(String firmId, String name, ProjectDetails details, {String? templateId}) =>
      _call('createProject', [firmId, name, details.toJson(), templateId], 'new-id');
  @override
  Future<void> updateProject(String projectId, String name, ProjectDetails details) =>
      _call('updateProject', [projectId, name, details.toJson()], null);
  @override
  Future<void> setProjectStatus(String projectId, ProjectStatus status) =>
      _call('setProjectStatus', [projectId, status], null);
  @override
  Future<void> setProjectMembers(String projectId, List<String> userIds) =>
      _call('setProjectMembers', [projectId, userIds], null);
  @override
  Future<String> addPhase(String projectId, String name) => _call('addPhase', [projectId, name], 'new-phase');
  @override
  Future<void> renamePhase(String phaseId, String name) => _call('renamePhase', [phaseId, name], null);
  @override
  Future<String> addActivity(String phaseId, String name, int days, {String? parentId}) =>
      _call('addActivity', [phaseId, name, days, parentId], 'new-activity');
  @override
  Future<void> updateActivity(String activityId, Map<String, dynamic> patch) =>
      _call('updateActivity', [activityId, patch], null);
  @override
  Future<void> deleteActivity(String activityId) => _call('deleteActivity', [activityId], null);
  @override
  Future<void> reorderActivities(String phaseId, List<String> activityIds) =>
      _call('reorderActivities', [phaseId, activityIds], null);
  @override
  Future<void> setDependencies(String activityId, List<String> dependsOn) =>
      _call('setDependencies', [activityId, dependsOn], null);
  @override
  Future<int> reschedule(String activityId, DateTime start, DateTime end) =>
      _call('reschedule', [activityId, start, end], rescheduleResult);
  @override
  Future<String> logProgress(String activityId, ActivityStatus status, int pct, String note) =>
      _call('logProgress', [activityId, status, pct, note], 'upd-1');
  @override
  Future<List<ActivityUpdate>> listActivityUpdates(String activityId) async => const [];
  @override
  Future<List<Snag>> listSnags(String projectId) async => snags;
  @override
  Future<String> createSnag(String activityId, String title, {String? room, String? ownerId, DateTime? dueDate}) =>
      _call('createSnag', [activityId, title, room, ownerId, dueDate], 'new-snag');
  @override
  Future<void> setSnagStatus(String snagId, SnagStatus status) => _call('setSnagStatus', [snagId, status], null);
  @override
  Future<List<Issue>> listIssues(String projectId) async => issues;
  @override
  Future<String> createIssue(String projectId, String title, {String? description, String? activityId, String? ownerId}) =>
      _call('createIssue', [projectId, title, description, activityId, ownerId], 'new-issue');
  @override
  Future<void> setIssueStatus(String issueId, IssueStatus status) => _call('setIssueStatus', [issueId, status], null);
  @override
  Future<List<Variation>> listVariations(String projectId) async => variations;
  @override
  Future<String> createVariation(String projectId, String title, int amountPaise, {String? description, String? activityId}) =>
      _call('createVariation', [projectId, title, amountPaise, description, activityId], 'new-var');
  @override
  Future<void> setVariationStatus(String variationId, VariationStatus status) =>
      _call('setVariationStatus', [variationId, status], null);
  @override
  Future<List<ProjectFile>> listFiles(String projectId, {FileKind? kind}) async =>
      [for (final f in files) if (kind == null || f.kind == kind) f];
  @override
  Future<ProjectFile> uploadFile(String firmId, String projectId, Uint8List bytes, String name, String? mime,
          FileKind kind, FileLinks links) =>
      _call(
          'uploadFile',
          [firmId, projectId, bytes.length, name, mime, kind, links],
          ProjectFile(
              id: 'file-1',
              kind: kind,
              path: '$firmId/projects/$projectId/file-1',
              name: name,
              sizeBytes: bytes.length,
              createdAt: DateTime(2026, 12, 1)));
  @override
  Future<void> deleteFile(String fileId) => _call('deleteFile', [fileId], null);
  @override
  Future<String> signedUrl(String path) async => 'https://example.invalid/$path';
  @override
  Future<List<ProjectComment>> listComments(String projectId) async => comments;
  @override
  Future<String> addComment(String projectId, String body, {bool clientVisible = false}) =>
      _call('addComment', [projectId, body, clientVisible], 'c1');
  @override
  Future<List<ProjectTemplate>> listTemplates(String firmId) async => templates;
  @override
  Future<String> saveAsTemplate(String projectId, String name, {String? replaceTemplateId}) =>
      _call('saveAsTemplate', [projectId, name, replaceTemplateId], 't-new');
  @override
  Future<void> setDefaultTemplate(String templateId) => _call('setDefaultTemplate', [templateId], null);
  @override
  Future<void> deleteTemplate(String templateId) => _call('deleteTemplate', [templateId], null);
}
