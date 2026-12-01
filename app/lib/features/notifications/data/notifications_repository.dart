import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../models/notification.dart';

/// One method per inbox RPC, named as the RPC in lower camel case, plus the live unread count.
abstract interface class NotificationsRepository {
  /// Own rows, newest first, at most 100.
  Future<List<AppNotification>> listNotifications(String firmId, bool unreadOnly);
  Future<int> unreadCount(String firmId);
  Future<void> markRead(List<String> ids);
  Future<void> markAllRead(String firmId);

  /// Every category, defaults filled in.
  Future<List<NotificationPref>> getNotificationPrefs(String firmId);
  Future<void> setNotificationPref(String firmId, AlertKind kind, bool inApp, bool email);

  /// The unread count now and after every change to the caller's notifications (Realtime). If the channel
  /// errors it falls back to polling [unreadCount] every 60 s.
  Stream<int> unreadStream(String firmId);
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseNotificationsRepository(ref.watch(supabaseClientProvider));
});

class SupabaseNotificationsRepository implements NotificationsRepository {
  SupabaseNotificationsRepository(this._client);

  final SupabaseClient _client;

  static const pollEvery = Duration(seconds: 60);

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  @override
  Future<List<AppNotification>> listNotifications(String firmId, bool unreadOnly) => guarded(() async {
        final rows =
            await _client.rpc('list_notifications', params: {'p_firm': firmId, 'p_unread_only': unreadOnly}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) AppNotification.fromJson(r)];
      });

  @override
  Future<int> unreadCount(String firmId) async => ((await _rpc<num?>('unread_count', {'p_firm': firmId})) ?? 0).toInt();

  @override
  Future<void> markRead(List<String> ids) => _rpc('mark_read', {'p_ids': ids});

  @override
  Future<void> markAllRead(String firmId) => _rpc('mark_all_read', {'p_firm': firmId});

  @override
  Future<List<NotificationPref>> getNotificationPrefs(String firmId) => guarded(() async {
        final rows = await _client.rpc('get_notification_prefs', params: {'p_firm': firmId}) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) NotificationPref.fromJson(r)];
      });

  @override
  Future<void> setNotificationPref(String firmId, AlertKind kind, bool inApp, bool email) => _rpc(
      'set_notification_pref', {'p_firm': firmId, 'p_kind': kind.db, 'p_in_app': inApp, 'p_email': email});

  @override
  Stream<int> unreadStream(String firmId) {
    final userId = _client.auth.currentUser?.id;
    RealtimeChannel? channel;
    Timer? poll;
    late final StreamController<int> out;

    Future<void> recount() async {
      try {
        final n = await unreadCount(firmId);
        if (!out.isClosed) out.add(n);
      } catch (_) {
        // Keep the last count; the next change or poll tries again.
      }
    }

    void startPolling() => poll ??= Timer.periodic(pollEvery, (_) => recount());

    out = StreamController<int>(
      onListen: () {
        recount();
        if (userId == null) {
          startPolling();
          return;
        }
        channel = _client
            .channel('inbox:$userId:$firmId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'notifications',
              filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: userId),
              callback: (_) => recount(),
            )
            .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.channelError || status == RealtimeSubscribeStatus.timedOut) {
            startPolling();
          }
        });
      },
      onCancel: () async {
        poll?.cancel();
        final c = channel;
        if (c != null) await _client.removeChannel(c);
      },
    );
    return out.stream;
  }
}
