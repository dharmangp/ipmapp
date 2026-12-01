/// The exception-alert categories; each person chooses in-app and email per category.
enum AlertKind {
  budgetCrossed('budget_crossed'),
  offSitePunch('off_site_punch'),
  missedPunchOut('missed_punch_out'),
  lowStock('low_stock'),
  overdueSnag('overdue_snag'),
  leadFollowUp('lead_follow_up'),
  approvalPending('approval_pending'),
  approvalOverdue('approval_overdue');

  const AlertKind(this.db);

  final String db;

  /// A kind this app doesn't know yet (added on the server later) reads as budget crossed rather than failing.
  static AlertKind fromDb(String v) => values.firstWhere((k) => k.db == v, orElse: () => budgetCrossed);
}

/// A row of the in-app inbox. [link] is an app route such as `/labour?tab=today`.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.createdAt,
    this.body,
    this.link,
    this.projectId,
    this.readAt,
  });

  final String id;
  final AlertKind kind;
  final String title;
  final String? body;
  final String? link;
  final String? projectId;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get unread => readAt == null;

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as String,
        kind: AlertKind.fromDb(j['kind'] as String),
        title: j['title'] as String,
        body: j['body'] as String?,
        link: j['link'] as String?,
        projectId: j['project_id'] as String?,
        readAt: j['read_at'] == null ? null : DateTime.parse(j['read_at'] as String).toLocal(),
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      );
}

class NotificationPref {
  const NotificationPref({required this.kind, required this.inApp, required this.email});

  final AlertKind kind;
  final bool inApp;
  final bool email;

  factory NotificationPref.fromJson(Map<String, dynamic> j) => NotificationPref(
        kind: AlertKind.fromDb(j['kind'] as String),
        inApp: j['in_app'] as bool? ?? true,
        email: j['email'] as bool? ?? false,
      );
}
