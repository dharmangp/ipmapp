import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/approvals_repository.dart';
import '../models/approval.dart';

ApprovalsRepository _repo(Ref ref) => ref.watch(approvalsRepositoryProvider);

final approvalItemsProvider =
    FutureProvider.family<List<ApprovalItem>, String>((ref, projectId) => _repo(ref).listApprovalItems(projectId));

final approvalItemProvider = FutureProvider.family<ApprovalItem, String>((ref, id) => _repo(ref).getApprovalItem(id));

final overdueApprovalsProvider =
    FutureProvider.family<List<OverdueApproval>, String>((ref, firmId) => _repo(ref).overdueApprovals(firmId));

final approvalFileUrlProvider = FutureProvider.family<String, String>((ref, path) => _repo(ref).fileUrl(path));

/// Re-reads approvals after a write.
void refreshApprovals(WidgetRef ref) {
  ref.invalidate(approvalItemsProvider);
  ref.invalidate(approvalItemProvider);
  ref.invalidate(overdueApprovalsProvider);
}
