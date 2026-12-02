import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/models/firm_status_summary.dart';

/// One row of `public.admin_list_firms`.
class OwnerFirm {
  const OwnerFirm({
    required this.id,
    required this.name,
    required this.status,
    required this.planId,
    required this.coreUsers,
    required this.activeProjects,
    required this.membersTotal,
    required this.storageBytes,
    required this.ownerEmail,
    required this.createdAt,
    required this.trialEndsAt,
    this.aiUsedMonth = 0,
  });

  factory OwnerFirm.fromJson(Map<String, dynamic> j) => OwnerFirm(
        id: j['id'] as String,
        name: j['name'] as String,
        status: FirmStatus.fromDb(j['status'] as String),
        planId: j['plan_id'] as String,
        coreUsers: j['core_users'] as int,
        activeProjects: j['active_projects'] as int,
        membersTotal: j['members_total'] as int,
        storageBytes: (j['storage_bytes'] as num).toInt(),
        ownerEmail: j['owner_email'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        trialEndsAt: DateTime.parse(j['trial_ends_at'] as String).toLocal(),
        aiUsedMonth: (j['ai_used_month'] as num?)?.toInt() ?? 0,
      );

  final String id;
  final String name;
  final FirmStatus status;
  final String planId;
  final int coreUsers;

  /// Projects counting toward the plan limit (planning, active, on hold).
  final int activeProjects;
  final int membersTotal;
  final int storageBytes;
  final String? ownerEmail;
  final DateTime createdAt;
  final DateTime trialEndsAt;

  /// AI requests this IST month.
  final int aiUsedMonth;
}

class PlanOption {
  const PlanOption({required this.id, required this.name, this.aiMonthlyLimit = 0});

  final String id;
  final String name;
  final int aiMonthlyLimit;
}

/// Seller details used on subscription invoices (keys seeded in `platform_settings`).
abstract final class PlatformSettingKeys {
  static const legalName = 'seller_legal_name';
  static const gstin = 'seller_gstin';
  static const stateCode = 'seller_state_code';
}

/// Platform-owner operations. Every call is re-checked by `assert_platform_admin()` on the server.
abstract interface class OwnerConsoleRepository {
  Future<List<OwnerFirm>> listFirms();

  Future<List<PlanOption>> listPlans();

  Future<void> setStatus(String firmId, FirmStatus status);

  Future<void> extendTrial(String firmId, int days);

  Future<void> setPlan(String firmId, String planId, int extraCoreUsers, int extraProjects);

  /// The monthly AI request limit for every firm on [planId].
  Future<void> setPlanAiLimit(String planId, int limit);

  Future<Map<String, dynamic>> exportFirm(String firmId);

  Future<Map<String, Object?>> getSettings();

  Future<void> setSetting(String key, Object? value);
}

final ownerConsoleRepositoryProvider =
    Provider<OwnerConsoleRepository>((ref) => SupabaseOwnerConsoleRepository(ref.watch(supabaseClientProvider)));

class SupabaseOwnerConsoleRepository implements OwnerConsoleRepository {
  SupabaseOwnerConsoleRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<OwnerFirm>> listFirms() => guarded(() async {
        final rows = await _client.rpc('admin_list_firms') as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) OwnerFirm.fromJson(r)];
      });

  @override
  Future<List<PlanOption>> listPlans() => guarded(() async {
        final rows = await _client.from('plans').select('id, name, ai_monthly_limit').eq('is_active', true).order('core_user_limit');
        return [for (final r in rows) PlanOption(id: r['id'] as String, name: r['name'] as String, aiMonthlyLimit: (r['ai_monthly_limit'] as num?)?.toInt() ?? 0)];
      });

  @override
  Future<void> setPlanAiLimit(String planId, int limit) =>
      guarded(() => _client.rpc('admin_set_plan_ai_limit', params: {'p_plan': planId, 'p_limit': limit}));

  @override
  Future<void> setStatus(String firmId, FirmStatus status) => guarded(
      () => _client.rpc('admin_set_firm_status', params: {'p_firm_id': firmId, 'p_status': status.db}));

  @override
  Future<void> extendTrial(String firmId, int days) =>
      guarded(() => _client.rpc('admin_extend_trial', params: {'p_firm_id': firmId, 'p_days': days}));

  @override
  Future<void> setPlan(String firmId, String planId, int extraCoreUsers, int extraProjects) =>
      guarded(() => _client.rpc('admin_set_plan', params: {
            'p_firm_id': firmId,
            'p_plan_id': planId,
            'p_extra_core_users': extraCoreUsers,
            'p_extra_projects': extraProjects,
          }));

  @override
  Future<Map<String, dynamic>> exportFirm(String firmId) => guarded(() async =>
      (await _client.rpc('admin_export_firm', params: {'p_firm_id': firmId})) as Map<String, dynamic>);

  @override
  Future<Map<String, Object?>> getSettings() => guarded(() async {
        final rows = await _client.from('platform_settings').select('key, value');
        return {for (final r in rows) r['key'] as String: r['value']};
      });

  @override
  Future<void> setSetting(String key, Object? value) =>
      guarded(() => _client.rpc('admin_set_platform_setting', params: {'p_key': key, 'p_value': value}));
}
