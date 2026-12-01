import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/transport_repository.dart';
import '../models/transport.dart';

TransportRepository _repo(Ref ref) => ref.watch(transportRepositoryProvider);

/// (firmId, filter): mine | to_approve | open | all.
final transportListProvider = FutureProvider.family<List<TransportRequest>, (String, String)>(
    (ref, k) => _repo(ref).listTransportRequests(k.$1, k.$2));

/// (firmId, requestId).
final transportRequestProvider =
    FutureProvider.family<TransportRequest, (String, String)>((ref, k) => _repo(ref).getTransportRequest(k.$1, k.$2));

final transportPhotoUrlProvider = FutureProvider.family<String, String>((ref, path) => _repo(ref).photoUrl(path));

/// Re-reads every transport list after a write.
void refreshTransport(WidgetRef ref) {
  ref.invalidate(transportListProvider);
  ref.invalidate(transportRequestProvider);
}
