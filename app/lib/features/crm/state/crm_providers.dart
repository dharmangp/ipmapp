import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/crm_repository.dart';
import '../models/lead.dart';

CrmRepository _repo(Ref ref) => ref.watch(crmRepositoryProvider);

/// (firmId, view, stage).
final leadsProvider = FutureProvider.family<List<Lead>, (String, String, LeadStage?)>(
    (ref, k) => _repo(ref).listLeads(k.$1, k.$2, k.$3));

/// (firmId, leadId).
final leadProvider = FutureProvider.family<Lead, (String, String)>((ref, k) => _repo(ref).getLead(k.$1, k.$2));

final leadCallsProvider = FutureProvider.family<List<LeadCall>, String>((ref, id) => _repo(ref).listLeadCalls(id));

final messageTemplatesProvider =
    FutureProvider.family<List<MessageTemplate>, String>((ref, firmId) => _repo(ref).listMessageTemplates(firmId));

/// Re-reads leads after a write.
void refreshLeads(WidgetRef ref) {
  ref.invalidate(leadsProvider);
  ref.invalidate(leadProvider);
  ref.invalidate(leadCallsProvider);
}
