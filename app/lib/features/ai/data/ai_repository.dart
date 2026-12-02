import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../projects/models/project.dart';
import '../models/ai.dart';

/// The `ai` Edge Function and the AI RPCs. Drafts are never saved here: the person saves them through the usual RPCs.
abstract interface class AiRepository {
  /// Calls the `ai` function for [feature] (project_setup, dpr, bill, material, ask) and returns its draft.
  /// Throws [AppException] with aiLimitReached, aiFailed, notAuthorized or invalidInput.
  Future<Map<String, dynamic>> draft(String feature, String firmId, Map<String, dynamic> input);
  Future<AiUsage> aiUsageMonth(String firmId);

  /// [proposal]: template_id?, skip_codes, days {code: n}, add [{phase_no, name, days}], budget? [{cost_head_id, amount_paise}].
  Future<String> createProjectFromProposal(String firmId, String name, ProjectDetails details, Map<String, dynamic> proposal);
}

final aiRepositoryProvider = Provider<AiRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseAiRepository(ref.watch(supabaseClientProvider));
});

class SupabaseAiRepository implements AiRepository {
  SupabaseAiRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<String, dynamic>> draft(String feature, String firmId, Map<String, dynamic> input) => guarded(() async {
        try {
          final r = await _client.functions.invoke('ai', body: {...input, 'feature': feature, 'firm_id': firmId});
          return Map<String, dynamic>.from((r.data as Map)['draft'] as Map);
        } on FunctionException catch (e) {
          final details = e.details;
          final code = details is Map ? details['error'] as String? : null;
          throw AppException(appErrorFromServerCode(code), e);
        }
      });

  @override
  Future<AiUsage> aiUsageMonth(String firmId) => guarded(() async =>
      AiUsage.fromJson(Map<String, dynamic>.from(await _client.rpc('ai_usage_month', params: {'p_firm': firmId}) as Map)));

  @override
  Future<String> createProjectFromProposal(String firmId, String name, ProjectDetails details, Map<String, dynamic> proposal) =>
      guarded(() async => await _client.rpc('create_project_from_proposal',
          params: {'p_firm': firmId, 'p_name': name, 'p_details': details.toJson(), 'p_proposal': proposal}) as String);
}
