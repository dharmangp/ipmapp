import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../models/app_role.dart';
import '../models/firm.dart';
import '../models/firm_status_summary.dart';

abstract interface class FirmRepository {
  /// Firms where the signed-in user has an active membership.
  Future<List<FirmSummary>> myFirms();

  Future<String> createFirm(String name, String? gstin);

  /// Creates the firm named at sign-up, once. Returns its id, or null.
  Future<String?> bootstrapFromSignup();

  /// Joins every firm that invited this user's confirmed email or phone. Returns how many.
  Future<int> acceptPendingInvitations();

  Future<FirmStatusSummary> statusSummary(String firmId);

  Future<bool> isPlatformAdmin();
}

final firmRepositoryProvider =
    Provider<FirmRepository>((ref) => SupabaseFirmRepository(ref.watch(supabaseClientProvider)));

/// Runs [call], converting failures to [AppException] so pages can show a specific message.
Future<T> guarded<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on AppException {
    rethrow;
  } catch (e) {
    throw AppException(appErrorFrom(e), e);
  }
}

class SupabaseFirmRepository implements FirmRepository {
  SupabaseFirmRepository(this._client);

  final SupabaseClient _client;

  String get _uid => _client.auth.currentUser!.id;

  @override
  Future<List<FirmSummary>> myFirms() => guarded(() async {
        final rows = await _client
            .from('firm_memberships')
            .select('roles, firms(id, name)')
            .eq('user_id', _uid)
            .eq('status', 'active');
        final firms = [
          for (final r in rows)
            FirmSummary(
              id: r['firms']['id'] as String,
              name: r['firms']['name'] as String,
              roles: [for (final role in r['roles'] as List) AppRole.fromDb(role as String)],
            ),
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return firms;
      });

  @override
  Future<String> createFirm(String name, String? gstin) => guarded(() async {
        final id = await _client.rpc('create_firm', params: {'p_name': name, 'p_gstin': gstin});
        return id as String;
      });

  @override
  Future<String?> bootstrapFromSignup() =>
      guarded(() async => await _client.rpc('bootstrap_firm_from_signup') as String?);

  @override
  Future<int> acceptPendingInvitations() =>
      guarded(() async => await _client.rpc('accept_pending_invitations') as int);

  @override
  Future<FirmStatusSummary> statusSummary(String firmId) => guarded(() async {
        final rows = await _client.rpc('firm_status_summary', params: {'p_firm_id': firmId}) as List;
        return FirmStatusSummary.fromJson(rows.first as Map<String, dynamic>);
      });

  @override
  Future<bool> isPlatformAdmin() => guarded(() async {
        final row = await _client.from('platform_admins').select('user_id').eq('user_id', _uid).maybeSingle();
        return row != null;
      });
}
