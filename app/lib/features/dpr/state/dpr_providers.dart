import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dpr_repository.dart';
import '../models/dpr.dart';

DprRepository _repo(Ref ref) => ref.watch(dprRepositoryProvider);

/// (projectId, date).
final dprProvider = FutureProvider.family<Dpr, (String, DateTime)>((ref, k) => _repo(ref).getDpr(k.$1, k.$2));

/// (projectId, from, to).
final dprListProvider = FutureProvider.family<List<DprListRow>, (String, DateTime, DateTime)>(
    (ref, k) => _repo(ref).listDprs(k.$1, k.$2, k.$3));

/// Re-reads DPRs after a write.
void refreshDpr(WidgetRef ref) {
  ref.invalidate(dprProvider);
  ref.invalidate(dprListProvider);
}
