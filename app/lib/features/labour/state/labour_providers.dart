import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/errors/app_error.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/state/session_controller.dart';
import '../../projects/data/projects_repository.dart';
import '../../projects/ui/project_form.dart' show currentLocation;
import '../data/labour_repository.dart';
import '../logic/punch_queue.dart';
import '../models/labour.dart';

LabourRepository _repo(Ref ref) => ref.watch(labourRepositoryProvider);

/// The last profile and month the person saw, so the punch screen works when the app opens with no signal.
abstract interface class LabourCache {
  Future<Map<String, dynamic>?> read(String key);
  Future<void> write(String key, Map<String, Object?> value);
}

class MemoryLabourCache implements LabourCache {
  final _data = <String, Map<String, dynamic>>{};

  @override
  Future<Map<String, dynamic>?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, Map<String, Object?> value) async =>
      _data[key] = jsonDecode(jsonEncode(value)) as Map<String, dynamic>;
}

class PrefsLabourCache implements LabourCache {
  PrefsLabourCache(this.userId);

  final String userId;
  final _prefs = SharedPreferencesAsync();

  @override
  Future<Map<String, dynamic>?> read(String key) async {
    try {
      final raw = await _prefs.getString('labour_cache.$userId.$key');
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, Map<String, Object?> value) async {
    try {
      await _prefs.setString('labour_cache.$userId.$key', jsonEncode(value));
    } catch (_) {
      // The cache is a convenience only.
    }
  }
}

final labourCacheProvider = Provider<LabourCache>((ref) {
  ref.watch(signedInScopeProvider);
  return PrefsLabourCache(ref.watch(supabaseClientProvider).auth.currentUser?.id ?? 'anon');
});

/// Fetches, remembers the result, and falls back to the remembered copy when there is no connection.
Future<T> _cached<T>(Ref ref, String key, Future<T> Function() fetch, T Function(Map<String, dynamic>) parse,
    Map<String, Object?>? Function(T) toJson) async {
  final cache = ref.watch(labourCacheProvider);
  try {
    final value = await fetch();
    final json = toJson(value);
    if (json != null) await cache.write(key, json);
    return value;
  } catch (e) {
    if (appErrorFrom(e) != AppErrorCode.network) rethrow;
    final stored = await cache.read(key);
    if (stored == null) rethrow;
    return parse(stored);
  }
}

final myLabourProfileProvider = FutureProvider.family<LabourProfile?, String>((ref, firmId) => _cached<LabourProfile?>(
    ref, 'profile.$firmId', () => _repo(ref).myLabourProfile(firmId), LabourProfile.fromJson, (p) => p?.toJson()));

/// (firm, first day of the month).
final myAttendanceProvider = FutureProvider.family<MyAttendance, (String, DateTime)>((ref, key) => _cached<MyAttendance>(
    ref, 'attendance.${key.$1}', () => _repo(ref).myAttendance(key.$1, key.$2), MyAttendance.fromJson, (m) => m.toJson()));

final peopleProvider = FutureProvider.family<List<Person>, String>((ref, firmId) => _repo(ref).listPeople(firmId));

final balanceProvider =
    FutureProvider.family<Balance, (String?, String?)>((ref, key) => _repo(ref).personBalance(key.$1, key.$2));

/// (project, date).
final boardProvider =
    FutureProvider.family<List<BoardRow>, (String, DateTime)>((ref, key) => _repo(ref).attendanceBoard(key.$1, key.$2));

/// (firm, filter).
final paymentsProvider =
    FutureProvider.family<List<Payment>, (String, String)>((ref, key) => _repo(ref).listPayments(key.$1, key.$2));

/// (firm, date).
final dayPlanProvider =
    FutureProvider.family<List<PlanEntry>, (String, DateTime)>((ref, key) => _repo(ref).dayPlan(key.$1, key.$2));

final planConflictsProvider =
    FutureProvider.family<List<PlanConflict>, (String, DateTime)>((ref, key) => _repo(ref).planConflicts(key.$1, key.$2));

/// (firm, first day of the month).
final salarySheetProvider =
    FutureProvider.family<SalarySheet?, (String, DateTime)>((ref, key) => _repo(ref).salarySheetFor(key.$1, key.$2));

/// The signed-in person's offline punch queue, kept per user on this device.
final punchQueueProvider = Provider<PunchQueue>((ref) {
  ref.watch(signedInScopeProvider);
  final userId = ref.watch(supabaseClientProvider).auth.currentUser?.id ?? 'anon';
  return PunchQueue(ref.watch(labourRepositoryProvider), SharedPrefsQueueStore(userId));
});

/// Punches waiting to sync, refreshed whenever the queue changes.
final queuedPunchesProvider = FutureProvider<List<PendingPunch>>((ref) {
  ref.watch(pendingPunchesProvider);
  return ref.watch(punchQueueProvider).queued();
});

/// Number of punches waiting to sync, kept current by the queue.
final pendingPunchesProvider = StreamProvider<int>((ref) async* {
  final queue = ref.watch(punchQueueProvider);
  yield await queue.pendingCount();
  yield* queue.pending;
});

/// Refreshes labour views after a change.
void refreshLabour(WidgetRef ref) {
  ref.invalidate(myAttendanceProvider);
  ref.invalidate(peopleProvider);
  ref.invalidate(balanceProvider);
  ref.invalidate(boardProvider);
  ref.invalidate(paymentsProvider);
  ref.invalidate(dayPlanProvider);
  ref.invalidate(planConflictsProvider);
  ref.invalidate(salarySheetProvider);
}

/// Where the device is. Overridden in tests.
abstract interface class LocationSource {
  /// Null when there is no fix (no permission, no signal, or more than 8 seconds).
  Future<(double, double)?> current();
}

class DeviceLocationSource implements LocationSource {
  @override
  Future<(double, double)?> current() =>
      currentLocation().timeout(const Duration(seconds: 8), onTimeout: () => null);
}

final locationSourceProvider = Provider<LocationSource>((_) => DeviceLocationSource());

/// A project's site: (lat, lng, geofence metres), or null coordinates when the site has none.
final projectSiteProvider = FutureProvider.family<(double?, double?, int), String>((ref, projectId) async {
  final p = await ref.watch(projectsRepositoryProvider).getProject(projectId);
  return (p.details.lat, p.details.lng, p.details.geofenceM);
});

final labourAlertsProvider =
    FutureProvider.family<LabourAlerts, String>((ref, firmId) => ref.watch(labourRepositoryProvider).labourAlerts(firmId));
