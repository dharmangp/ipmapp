import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/notifications_repository.dart';
import '../models/notification.dart';

NotificationsRepository _repo(Ref ref) => ref.watch(notificationsRepositoryProvider);

/// (firmId, unreadOnly).
final notificationsProvider = FutureProvider.family<List<AppNotification>, (String, bool)>(
    (ref, k) => _repo(ref).listNotifications(k.$1, k.$2));

/// The live unread count for the bell.
final unreadCountProvider = StreamProvider.family<int, String>((ref, firmId) => _repo(ref).unreadStream(firmId));

final notificationPrefsProvider =
    FutureProvider.family<List<NotificationPref>, String>((ref, firmId) => _repo(ref).getNotificationPrefs(firmId));
