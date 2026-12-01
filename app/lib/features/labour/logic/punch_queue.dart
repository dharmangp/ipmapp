import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/errors/app_error.dart';
import '../data/labour_repository.dart';

/// A punch waiting to reach the server. [id] is made on the device, so sending it twice is harmless.
class PendingPunch {
  const PendingPunch({
    required this.id,
    required this.firmId,
    required this.json,
    required this.photos,
    required this.queuedAt,
    this.error,
  });

  factory PendingPunch.fromStored(Map<String, dynamic> j) => PendingPunch(
        id: j['id'] as String,
        firmId: j['firm_id'] as String,
        json: (j['json'] as Map).cast<String, Object?>(),
        photos: [for (final p in (j['photos'] as List)) base64Decode(p as String)],
        queuedAt: DateTime.parse(j['queued_at'] as String),
        error: j['error'] == null ? null : AppErrorCode.values.byName(j['error'] as String),
      );

  final String id;
  final String firmId;

  /// The `record_punch` payload without `photo_paths` (added after upload).
  final Map<String, Object?> json;
  final List<Uint8List> photos;
  final DateTime queuedAt;

  /// Set when the server refused the punch; it then waits in the failed list for the person to see.
  final AppErrorCode? error;

  PendingPunch failedWith(AppErrorCode code) =>
      PendingPunch(id: id, firmId: firmId, json: json, photos: photos, queuedAt: queuedAt, error: code);

  Map<String, Object?> toStored() => {
        'id': id,
        'firm_id': firmId,
        'json': json,
        'photos': [for (final p in photos) base64Encode(p)],
        'queued_at': queuedAt.toIso8601String(),
        'error': error?.name,
      };
}

/// Where queued punches live between app runs.
abstract interface class QueueStore {
  Future<List<Map<String, dynamic>>> load();
  Future<void> save(List<Map<String, Object?>> items);
}

class MemoryQueueStore implements QueueStore {
  List<Map<String, dynamic>> _items = [];

  @override
  Future<List<Map<String, dynamic>>> load() async => [for (final i in _items) Map.of(i)];

  @override
  Future<void> save(List<Map<String, Object?>> items) async => _items = [for (final i in items) Map<String, dynamic>.of(i)];
}

/// JSON in SharedPreferences under `punch_queue.<userId>`, at most [maxItems] entries (oldest dropped).
class SharedPrefsQueueStore implements QueueStore {
  SharedPrefsQueueStore(this.userId);

  static const maxItems = 20;
  final String userId;
  final _prefs = SharedPreferencesAsync();

  String get _key => 'punch_queue.$userId';

  @override
  Future<List<Map<String, dynamic>>> load() async {
    try {
      final raw = await _prefs.getString(_key);
      if (raw == null) return [];
      return [for (final e in jsonDecode(raw) as List) (e as Map).cast<String, dynamic>()];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> save(List<Map<String, Object?>> items) async {
    final kept = items.length > maxItems ? items.sublist(items.length - maxItems) : items;
    await _prefs.setString(_key, jsonEncode(kept));
  }
}

/// Thrown when too many punches are already waiting on this device.
class PunchQueueFull implements Exception {
  const PunchQueueFull();
}

/// Holds punches until the server has them: uploads the photos, then calls `record_punch`.
/// A network failure keeps the punch for the next try; a refusal moves it to the failed list.
/// Every change to the store goes through one lock, and a sync removes or marks items by id, so a punch
/// queued while a sync is running is never overwritten.
class PunchQueue {
  PunchQueue(this._repo, this._store);

  static const maxPending = 20;
  final LabourRepository _repo;
  final QueueStore _store;
  final _changes = StreamController<int>.broadcast();
  Future<void> _lock = Future.value();
  Future<int>? _running;

  /// Emits the number of punches still waiting whenever it changes.
  Stream<int> get pending => _changes.stream;

  Future<T> _locked<T>(Future<T> Function() body) {
    final result = _lock.then((_) => body());
    _lock = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<List<PendingPunch>> _all() async => [for (final j in await _store.load()) PendingPunch.fromStored(j)];

  Future<void> _write(List<PendingPunch> items) async {
    await _store.save([for (final p in items) p.toStored()]);
    _changes.add(items.where((p) => p.error == null).length);
  }

  Future<int> pendingCount() async => (await _all()).where((p) => p.error == null).length;

  /// Punches still waiting to sync, oldest first.
  Future<List<PendingPunch>> queued() async => (await _all()).where((p) => p.error == null).toList();

  Future<List<PendingPunch>> failed() async => (await _all()).where((p) => p.error != null).toList();

  /// Throws [PunchQueueFull] when [maxPending] punches are already waiting.
  Future<void> enqueue(PendingPunch punch) => _locked(() async {
        final items = await _all();
        if (items.where((p) => p.error == null).length >= maxPending) throw const PunchQueueFull();
        await _write([...items, punch]);
      });

  Future<void> dismissFailed(String id) => _locked(() async => _write([for (final p in await _all()) if (p.id != id) p]));

  /// Sends what's waiting, oldest first. Returns how many reached the server. Concurrent calls share one run.
  Future<int> flush() => _running ??= _flush().whenComplete(() => _running = null);

  Future<int> _flush() async {
    var sent = 0;
    for (final p in await queued()) {
      try {
        final paths = <String>[
          for (var i = 0; i < p.photos.length; i++) await _repo.uploadPunchPhoto(p.firmId, p.id, i, p.photos[i]),
        ];
        await _repo.recordPunch({...p.json, 'photo_paths': paths});
        await _locked(() async => _write([for (final x in await _all()) if (x.id != p.id) x]));
        sent++;
      } catch (e) {
        final code = appErrorFrom(e);
        if (code == AppErrorCode.network || code == AppErrorCode.unknown) break; // try again later
        await _locked(() async => _write([for (final x in await _all()) x.id == p.id ? x.failedWith(code) : x]));
      }
    }
    return sent;
  }
}
