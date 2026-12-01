import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../projects/data/projects_repository.dart' show projectFilesBucket;
import '../models/approval.dart';

/// `{firm}/projects/{project}/approvals/{item}/{uuid}.{ext}`.
String approvalFilePath(String firmId, String projectId, String itemId, String name, [String? id]) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? 'bin' : name.substring(dot + 1).toLowerCase();
  return '$firmId/projects/$projectId/approvals/$itemId/${id ?? const Uuid().v4()}.$ext';
}

/// One method per design-approval RPC, named as the RPC in lower camel case, plus file upload and URLs.
abstract interface class ApprovalsRepository {
  /// [item] keys: id?, title, room, category, due_date, blocks_activities, activity_ids.
  Future<String> upsertApprovalItem(String projectId, Map<String, dynamic> item);

  /// [option] keys: label, code, brand, price_diff_paise, notes, files [{path, name, mime}].
  Future<String> addApprovalOption(String itemId, Map<String, dynamic> option);
  Future<void> deleteApprovalOption(String optionId);
  Future<void> sendApproval(String itemId);
  Future<void> respondApproval(String itemId, String? optionId, ApprovalResponseKind response, String? comment);

  /// Returns the new draft variation's id.
  Future<String> changeApprovedItem(String itemId, String reason, int amountPaise);
  Future<List<ApprovalItem>> listApprovalItems(String projectId);
  Future<ApprovalItem> getApprovalItem(String itemId);
  Future<List<OverdueApproval>> overdueApprovals(String firmId);

  /// Uploads an option file under the item's folder and returns its path.
  Future<String> uploadOptionFile(String firmId, String projectId, String itemId, String name, Uint8List bytes, String? mime);
  Future<String> fileUrl(String path);
}

final approvalsRepositoryProvider = Provider<ApprovalsRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseApprovalsRepository(ref.watch(supabaseClientProvider));
});

class SupabaseApprovalsRepository implements ApprovalsRepository {
  SupabaseApprovalsRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  Future<List<T>> _rows<T>(String fn, Map<String, dynamic> params, T Function(Map<String, dynamic>) parse) =>
      guarded(() async {
        final rows = await _client.rpc(fn, params: params) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) parse(r)];
      });

  @override
  Future<String> upsertApprovalItem(String projectId, Map<String, dynamic> item) =>
      _rpc('upsert_approval_item', {'p_project': projectId, 'p': item});

  @override
  Future<String> addApprovalOption(String itemId, Map<String, dynamic> option) =>
      _rpc('add_approval_option', {'p_item': itemId, 'p': option});

  @override
  Future<void> deleteApprovalOption(String optionId) => _rpc('delete_approval_option', {'p_option': optionId});

  @override
  Future<void> sendApproval(String itemId) => _rpc('send_approval', {'p_item': itemId});

  @override
  Future<void> respondApproval(String itemId, String? optionId, ApprovalResponseKind response, String? comment) => _rpc(
      'respond_approval', {'p_item': itemId, 'p_option': optionId, 'p_response': response.db, 'p_comment': comment});

  @override
  Future<String> changeApprovedItem(String itemId, String reason, int amountPaise) =>
      _rpc('change_approved_item', {'p_item': itemId, 'p_reason': reason, 'p_amount_paise': amountPaise});

  @override
  Future<List<ApprovalItem>> listApprovalItems(String projectId) =>
      _rows('list_approval_items', {'p_project': projectId}, ApprovalItem.fromJson);

  @override
  Future<ApprovalItem> getApprovalItem(String itemId) async =>
      ApprovalItem.fromJson(await _rpc<Map<String, dynamic>>('get_approval_item', {'p_item': itemId}));

  @override
  Future<List<OverdueApproval>> overdueApprovals(String firmId) =>
      _rows('overdue_approvals', {'p_firm': firmId}, OverdueApproval.fromJson);

  @override
  Future<String> uploadOptionFile(String firmId, String projectId, String itemId, String name, Uint8List bytes, String? mime) =>
      guarded(() async {
        final path = approvalFilePath(firmId, projectId, itemId, name);
        await _client.storage
            .from(projectFilesBucket)
            .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime ?? 'application/octet-stream'));
        return path;
      });

  @override
  Future<String> fileUrl(String path) => guarded(() => _client.storage.from(projectFilesBucket).createSignedUrl(path, 3600));
}
