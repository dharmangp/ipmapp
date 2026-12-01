import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../labour/models/labour.dart' show dbDay;
import '../models/lead.dart';

/// One method per CRM RPC, named as the RPC in lower camel case, plus the templates table read.
abstract interface class CrmRepository {
  /// [lead] keys: id?, name, phone, email, source, project_type, area_sqft, budget_paise, location, tags, owner_id,
  /// next_follow_up, follow_up_note.
  Future<String> upsertLead(String firmId, Map<String, dynamic> lead);
  Future<void> setLeadStage(String leadId, LeadStage stage, String? reason);
  Future<String> logLeadCall(String leadId, CallOutcome outcome, String? note, DateTime? nextFollowUp);

  /// [view]: today | tomorrow | overdue | open | all.
  Future<List<Lead>> listLeads(String firmId, String view, LeadStage? stage);
  Future<Lead> getLead(String firmId, String leadId);
  Future<List<LeadCall>> listLeadCalls(String leadId);
  Future<ImportResult> importLeads(String firmId, List<Map<String, dynamic>> rows);
  Future<List<Lead>> exportLeads(String firmId);
  Future<List<MessageTemplate>> listMessageTemplates(String firmId);
  Future<String> upsertMessageTemplate(String firmId, Map<String, dynamic> template);
  Future<void> deleteMessageTemplate(String templateId);

  /// [project] keys: name?, start_date, site_address, template_id?. Returns the new project id.
  Future<String> convertLead(String leadId, Map<String, dynamic> project);
}

final crmRepositoryProvider = Provider<CrmRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseCrmRepository(ref.watch(supabaseClientProvider));
});

class SupabaseCrmRepository implements CrmRepository {
  SupabaseCrmRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  Future<List<T>> _rows<T>(String fn, Map<String, dynamic> params, T Function(Map<String, dynamic>) parse) =>
      guarded(() async {
        final rows = await _client.rpc(fn, params: params) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) parse(r)];
      });

  @override
  Future<String> upsertLead(String firmId, Map<String, dynamic> lead) => _rpc('upsert_lead', {'p_firm': firmId, 'p': lead});

  @override
  Future<void> setLeadStage(String leadId, LeadStage stage, String? reason) =>
      _rpc('set_lead_stage', {'p_lead': leadId, 'p_stage': stage.db, 'p_reason': reason});

  @override
  Future<String> logLeadCall(String leadId, CallOutcome outcome, String? note, DateTime? nextFollowUp) => _rpc('log_lead_call', {
        'p_lead': leadId,
        'p_outcome': outcome.db,
        'p_note': note,
        'p_next_follow_up': nextFollowUp == null ? null : dbDay(nextFollowUp),
      });

  @override
  Future<List<Lead>> listLeads(String firmId, String view, LeadStage? stage) =>
      _rows('list_leads', {'p_firm': firmId, 'p_view': view, 'p_stage': stage?.db}, Lead.fromJson);

  @override
  Future<Lead> getLead(String firmId, String leadId) async =>
      (await listLeads(firmId, 'all', null)).firstWhere((l) => l.id == leadId, orElse: () => throw StateError('lead not visible'));

  @override
  Future<List<LeadCall>> listLeadCalls(String leadId) => _rows('list_lead_calls', {'p_lead': leadId}, LeadCall.fromJson);

  @override
  Future<ImportResult> importLeads(String firmId, List<Map<String, dynamic>> rows) async =>
      ImportResult.fromJson(await _rpc<Map<String, dynamic>>('import_leads', {'p_firm': firmId, 'p_rows': rows}));

  @override
  Future<List<Lead>> exportLeads(String firmId) => _rows('export_leads', {'p_firm': firmId}, Lead.fromJson);

  @override
  Future<List<MessageTemplate>> listMessageTemplates(String firmId) => guarded(() async {
        final rows = await _client.from('message_templates').select().eq('firm_id', firmId).order('name', ascending: true);
        return [for (final r in rows) MessageTemplate.fromJson(r)];
      });

  @override
  Future<String> upsertMessageTemplate(String firmId, Map<String, dynamic> template) =>
      _rpc('upsert_message_template', {'p_firm': firmId, 'p': template});

  @override
  Future<void> deleteMessageTemplate(String templateId) => _rpc('delete_message_template', {'p_id': templateId});

  @override
  Future<String> convertLead(String leadId, Map<String, dynamic> project) =>
      _rpc('convert_lead', {'p_lead': leadId, 'p': project});
}
