import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/firm/models/app_role.dart';
import 'package:ipmapp/features/home/ui/home_page.dart';
import 'package:ipmapp/features/notifications/data/notifications_repository.dart';
import 'package:ipmapp/features/notifications/models/notification.dart';
import 'package:ipmapp/features/notifications/ui/inbox_bell.dart';
import 'package:ipmapp/features/notifications/ui/inbox_page.dart';
import 'package:ipmapp/features/notifications/ui/notification_prefs_page.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:ipmapp/features/reports/data/reports_repository.dart';
import 'package:ipmapp/features/reports/models/report.dart';
import 'package:ipmapp/features/reports/ui/reports_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_notifications_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_reports_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

class _Pickers extends Pickers {
  final saved = <String>[];

  @override
  Future<bool> saveFile(String fileName, Uint8List bytes, String mimeType) async {
    saved.add(fileName);
    return true;
  }
}

final _payments = ReportTable.fromJson({
  'title': 'Payments register',
  'subtitle': '01 Dec 2026 – 31 Dec 2026',
  'columns': ['Date', 'Party', 'Kind', 'Mode', 'Reference', 'Amount'],
  'rows': [
    ['02 Dec 2026', 'Steel House', 'Vendor', 'UPI', 'UTR1', '₹10,000'],
  ],
  'totals': ['', '', '', '', 'Total out', '₹10,000'],
});

Future<FakeNotificationsRepository> _pumpInbox(WidgetTester tester, String initial) async {
  final repo = FakeNotificationsRepository();
  repo.results['listNotifications'] = () => Future.value([
        AppNotification.fromJson({
          'id': 'n1', 'kind': 'off_site_punch', 'title': 'Off-site punch · Ramesh', 'body': '420 m from Sharma',
          'link': '/labour?tab=today', 'project_id': 'p1', 'read_at': null, 'created_at': '2026-12-01T05:00:00Z',
        }),
      ]);
  repo.results['getNotificationPrefs'] = () => Future.value([
        for (final k in AlertKind.values) NotificationPref(kind: k, inApp: true, email: false),
      ]);
  await pumpRouted(tester,
      initial: initial,
      routes: [
        GoRoute(
            path: '/bell', builder: (_, _) => Scaffold(appBar: AppBar(actions: const [InboxBell()]), body: const SizedBox())),
        GoRoute(path: '/inbox', builder: (_, _) => const InboxPage()),
        GoRoute(path: '/settings/notifications', builder: (_, _) => const NotificationPrefsPage()),
        stubRoute('/labour'),
      ],
      overrides: [
        ...signedInOverrides(),
        notificationsRepositoryProvider.overrideWithValue(repo),
      ]);
  return repo;
}

Future<void> _pumpHome(WidgetTester tester, Dashboard dash, {List<AppRole> roles = const [AppRole.admin]}) async {
  final reports = FakeReportsRepository()..results['dashboard'] = () => Future.value(dash);
  await pumpRouted(tester,
      initial: '/',
      size: const Size(800, 2400),
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: HomePage())),
        stubRoute('/materials/requests/:id'),
        stubRoute('/transport/:id'),
        stubRoute('/projects/:id'),
      ],
      overrides: [
        ...signedInOverrides(roles: roles, permissions: const {}),
        reportsRepositoryProvider.overrideWithValue(reports),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
      ]);
}

Future<(FakeReportsRepository, _Pickers)> _pumpReports(WidgetTester tester) async {
  final reports = FakeReportsRepository();
  reports.results['reportTable'] = () => Future.value(_payments);
  reports.results['listReportSchedules'] = () => Future.value(<ReportSchedule>[]);
  reports.results['upsertReportSchedule'] = () => Future.value('s1');
  final pickers = _Pickers();
  await pumpRouted(tester,
      initial: '/reports',
      size: const Size(1000, 2000),
      routes: [GoRoute(path: '/reports', builder: (_, _) => const ReportsPage())],
      overrides: [
        ...signedInOverrides(permissions: const {'reports.manage', 'money.view'}),
        reportsRepositoryProvider.overrideWithValue(reports),
        projectsRepositoryProvider
            .overrideWithValue(FakeProjectsRepository()..projects = [fakeSummary('p1', 'Sharma Residence')]),
        pickersProvider.overrideWithValue(pickers),
      ]);
  return (reports, pickers);
}

void main() {
  testWidgets('the bell shows the unread count, nothing at 0 and 9+ above 9', (tester) async {
    final repo = await _pumpInbox(tester, '/bell');
    repo.unread.add(3);
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
    repo.unread.add(0);
    await tester.pumpAndSettle();
    expect(find.text('0'), findsNothing);
    expect(find.text('3'), findsNothing);
    repo.unread.add(12);
    await tester.pumpAndSettle();
    expect(find.text('9+'), findsOneWidget);
  });

  testWidgets('tapping a notification marks it read and opens its link', (tester) async {
    final repo = await _pumpInbox(tester, '/inbox');
    expect(find.text('Off-site punch · Ramesh'), findsOneWidget);
    await tester.tap(find.text('Off-site punch · Ramesh'));
    await tester.pumpAndSettle();
    expect(repo.last('markRead'), [
      ['n1'],
    ]);
    expect(find.text('route:/labour?tab=today'), findsOneWidget);
  });

  testWidgets('turning on email for Low stock saves the preference', (tester) async {
    final repo = await _pumpInbox(tester, '/settings/notifications');
    await tester.tap(find.byKey(const Key('pref.low_stock.email')));
    await tester.pumpAndSettle();
    expect(repo.last('setNotificationPref'), ['f1', AlertKind.lowStock, true, true]);
  });

  testWidgets('a site engineer sees today\'s plan and no owner section', (tester) async {
    await _pumpHome(
        tester,
        Dashboard.fromJson({
          'site': {
            'today_plan': [{'project_id': 'p1', 'project': 'Sharma Residence', 'name': 'Ramesh', 'kind': 'worker'}],
            'attendance': {'planned': 4, 'present': 3},
            'open_issues': [{'project_id': 'p1', 'project': 'Sharma Residence', 'id': 'i1', 'title': 'Water leak', 'days_open': 2}],
          },
        }),
        roles: const [AppRole.siteEngineer]);
    expect(find.text("Today's plan"), findsOneWidget);
    expect(find.textContaining('Ramesh'), findsOneWidget);
    expect(find.byKey(const Key('dash.owner')), findsNothing);
    expect(find.byKey(const Key('dash.site')), findsOneWidget);
  });

  testWidgets('an admin sees requests waiting more than 2 days', (tester) async {
    await _pumpHome(
        tester,
        Dashboard.fromJson({
          'owner': {
            'projects': [{'id': 'p1', 'name': 'Sharma Residence', 'health': 'red', 'pct': 40, 'budget_paise': 100000000, 'spent_paise': 25000000}],
            'payments': {'vendor_due_7d_paise': 0, 'client_balance_due_paise': 0, 'to_confirm': 0},
            'expenses': {'month_paise': 0, 'to_approve': 1},
            'approvals': {'material_requests': 1, 'transport_requests': 0, 'expenses': 1, 'contractor_requests': 0},
            'stock_low': 0,
            'waiting_2d': [{'kind': 'material', 'id': 'r4', 'number': 4, 'title': 'Cement for slab', 'days': 3}],
          },
        }));
    expect(find.text('Waiting more than 2 days'), findsOneWidget);
    expect(find.text('MR-0004 · 3 days'), findsOneWidget);
    await tester.tap(find.text('MR-0004 · 3 days'));
    await tester.pumpAndSettle();
    expect(find.text('route:/materials/requests/r4'), findsOneWidget);
  });

  testWidgets('the payments preview exports to Excel', (tester) async {
    final (repo, pickers) = await _pumpReports(tester);
    await tester.tap(find.byKey(const Key('report.kind.payments')));
    await tester.pumpAndSettle();
    expect(repo.last('reportTable')[1], ReportKind.payments);
    expect(find.text('Steel House'), findsOneWidget);
    expect(find.text('Total out'), findsOneWidget);
    await tester.tap(find.byKey(const Key('report.xlsx')));
    await tester.pumpAndSettle();
    expect(pickers.saved.single, endsWith('.xlsx'));
  });

  testWidgets('the schedule sheet: DPR is daily and needs a project; a bad email blocks Save', (tester) async {
    final (repo, _) = await _pumpReports(tester);
    await tester.tap(find.byKey(const Key('schedule.new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('schedule.kind.dpr')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('schedule.freq.daily')), findsOneWidget);
    expect(find.byKey(const Key('schedule.freq.weekly')), findsNothing);
    await tester.enterText(find.byKey(const Key('schedule.email')), 'owner@acme.in');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('schedule.save'))).onPressed, isNull); // no project

    await tester.tap(find.byKey(const Key('schedule.kind.project_summary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('schedule.freq.daily')), findsNothing);
    expect(tester.widget<FilledButton>(find.byKey(const Key('schedule.save'))).onPressed, isNotNull);
    await tester.enterText(find.byKey(const Key('schedule.email')), 'x@');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('x@'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('schedule.save'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('schedule.email.remove.x@')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('schedule.save')));
    await tester.pumpAndSettle();
    final s = repo.last('upsertReportSchedule')[1] as ReportSchedule;
    expect(s.kind, ReportKind.projectSummary);
    expect(s.frequency, ReportFrequency.weekly);
    expect(s.recipients, ['owner@acme.in']);
  });
}
