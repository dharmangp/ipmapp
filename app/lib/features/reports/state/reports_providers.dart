import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/reports_repository.dart';
import '../models/report.dart';

ReportsRepository _repo(Ref ref) => ref.watch(reportsRepositoryProvider);

/// (firmId, kind, projectId, from, to).
final reportTableProvider = FutureProvider.family<ReportTable, (String, ReportKind, String?, DateTime, DateTime)>(
    (ref, k) => _repo(ref).reportTable(k.$1, k.$2, k.$3, k.$4, k.$5));

final reportSchedulesProvider =
    FutureProvider.family<List<ReportSchedule>, String>((ref, firmId) => _repo(ref).listReportSchedules(firmId));

final dashboardProvider = FutureProvider.family<Dashboard, String>((ref, firmId) => _repo(ref).dashboard(firmId));
