import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../projects/data/projects_repository.dart' show projectFilesBucket;
import '../models/transport.dart';

/// `{firm}/transport/{request}/{uuid}.jpg`: pickup and drop proof photos.
String transportPhotoPath(String firmId, String requestId, [String? name]) =>
    '$firmId/transport/$requestId/${name ?? const Uuid().v4()}.jpg';

/// One method per transport RPC, named as the RPC in lower camel case, plus photo upload and reads.
abstract interface class TransportRepository {
  /// [request] keys: kind, title, details, activity_id, from_location, to_location, qty, needed_on, days.
  Future<String> createTransportRequest(String projectId, Map<String, dynamic> request);
  Future<void> updateTransportRequest(String id, Map<String, dynamic> request);
  Future<void> submitTransportRequest(String id);
  Future<void> decideTransportRequest(String id, bool approve, String? reason);
  Future<void> assignTransport(String id, String vendorId, String? riderId, int? amountPaise);
  Future<void> startTransport(String id, List<String> photos);
  Future<void> completeTransport(String id, List<String> photos);
  Future<void> cancelTransport(String id);

  /// [filter]: mine | to_approve | open | all. Newest first.
  Future<List<TransportRequest>> listTransportRequests(String firmId, String filter);

  /// One request, through the same visibility as the list.
  Future<TransportRequest> getTransportRequest(String firmId, String id);

  /// Uploads a proof photo and returns its storage path.
  Future<String> uploadTransportPhoto(String firmId, String requestId, Uint8List bytes);

  /// A short-lived URL for a photo.
  Future<String> photoUrl(String path);
}

final transportRepositoryProvider = Provider<TransportRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseTransportRepository(ref.watch(supabaseClientProvider));
});

class SupabaseTransportRepository implements TransportRepository {
  SupabaseTransportRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<String> createTransportRequest(String projectId, Map<String, dynamic> request) =>
      _rpc('create_transport_request', {'p_project': projectId, 'p': request});

  @override
  Future<void> updateTransportRequest(String id, Map<String, dynamic> request) =>
      _rpc('update_transport_request', {'p_id': id, 'p': request});

  @override
  Future<void> submitTransportRequest(String id) => _rpc('submit_transport_request', {'p_id': id});

  @override
  Future<void> decideTransportRequest(String id, bool approve, String? reason) =>
      _rpc('decide_transport_request', {'p_id': id, 'p_approve': approve, 'p_reason': reason});

  @override
  Future<void> assignTransport(String id, String vendorId, String? riderId, int? amountPaise) => _rpc(
      'assign_transport', {'p_id': id, 'p_vendor': vendorId, 'p_rider': riderId, 'p_amount': amountPaise});

  @override
  Future<void> startTransport(String id, List<String> photos) =>
      _rpc('start_transport', {'p_id': id, 'p_photos': photos});

  @override
  Future<void> completeTransport(String id, List<String> photos) =>
      _rpc('complete_transport', {'p_id': id, 'p_photos': photos});

  @override
  Future<void> cancelTransport(String id) => _rpc('cancel_transport', {'p_id': id});

  @override
  Future<List<TransportRequest>> listTransportRequests(String firmId, String filter) => guarded(() async {
        final rows = await _client.rpc('list_transport_requests', params: {'p_firm': firmId, 'p_filter': filter}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) TransportRequest.fromJson(r)];
      });

  @override
  Future<TransportRequest> getTransportRequest(String firmId, String id) async {
    final all = await listTransportRequests(firmId, 'all');
    return all.firstWhere((r) => r.id == id, orElse: () => throw StateError('transport request not visible'));
  }

  @override
  Future<String> uploadTransportPhoto(String firmId, String requestId, Uint8List bytes) => guarded(() async {
        final path = transportPhotoPath(firmId, requestId);
        await _client.storage
            .from(projectFilesBucket)
            .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
        return path;
      });

  @override
  Future<String> photoUrl(String path) =>
      guarded(() => _client.storage.from(projectFilesBucket).createSignedUrl(path, 3600));
}
