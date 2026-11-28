import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/firm_repository.dart';
import '../models/firm_status_summary.dart';

/// Status, write mode and seat use for one firm.
final firmStatusSummaryProvider = FutureProvider.family<FirmStatusSummary, String>(
  (ref, firmId) => ref.watch(firmRepositoryProvider).statusSummary(firmId),
);
