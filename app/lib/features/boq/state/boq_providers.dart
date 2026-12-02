import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/boq_repository.dart';
import '../models/boq.dart';

BoqRepository _repo(Ref ref) => ref.watch(boqRepositoryProvider);

final boqSummaryProvider = FutureProvider.family<BoqSummary, String>((ref, projectId) => _repo(ref).boqSummary(projectId));

final mbEntriesProvider = FutureProvider.family<List<MbEntry>, String>((ref, lineId) => _repo(ref).listMbEntries(lineId));

/// Re-reads BOQ data after a write.
void refreshBoq(WidgetRef ref) {
  ref.invalidate(boqSummaryProvider);
  ref.invalidate(mbEntriesProvider);
}
