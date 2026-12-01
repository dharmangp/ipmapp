import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/state/session_controller.dart';
import '../models/dpr.dart';

/// `dpr:{project}:{date}`.
String dprDraftKey(String projectId, DateTime date) => 'dpr:$projectId:${dbDay(date)}';

/// The DPR's five text fields kept on the device while offline, saved when back online.
abstract interface class DprDraftCache {
  Future<DprFields?> read(String projectId, DateTime date);
  Future<void> write(String projectId, DateTime date, DprFields fields);
  Future<void> clear(String projectId, DateTime date);
}

class MemoryDprDraftCache implements DprDraftCache {
  final _data = <String, Map<String, String>>{};

  @override
  Future<DprFields?> read(String projectId, DateTime date) async {
    final j = _data[dprDraftKey(projectId, date)];
    return j == null ? null : DprFields.fromJson(j);
  }

  @override
  Future<void> write(String projectId, DateTime date, DprFields fields) async =>
      _data[dprDraftKey(projectId, date)] = fields.toJson();

  @override
  Future<void> clear(String projectId, DateTime date) async => _data.remove(dprDraftKey(projectId, date));
}

class PrefsDprDraftCache implements DprDraftCache {
  PrefsDprDraftCache(this.userId);

  final String userId;
  final _prefs = SharedPreferencesAsync();

  String _key(String projectId, DateTime date) => 'dpr_draft.$userId.${dprDraftKey(projectId, date)}';

  @override
  Future<DprFields?> read(String projectId, DateTime date) async {
    try {
      final raw = await _prefs.getString(_key(projectId, date));
      return raw == null ? null : DprFields.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String projectId, DateTime date, DprFields fields) async {
    try {
      await _prefs.setString(_key(projectId, date), jsonEncode(fields.toJson()));
    } catch (_) {
      // The cache is a convenience only.
    }
  }

  @override
  Future<void> clear(String projectId, DateTime date) async {
    try {
      await _prefs.remove(_key(projectId, date));
    } catch (_) {
      // Nothing to clear.
    }
  }
}

final dprDraftCacheProvider = Provider<DprDraftCache>((ref) {
  ref.watch(signedInScopeProvider);
  return PrefsDprDraftCache(ref.watch(supabaseClientProvider).auth.currentUser?.id ?? 'anon');
});
