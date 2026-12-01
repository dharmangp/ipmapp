import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/import/xlsx.dart';
import 'package:ipmapp/features/dpr/logic/dpr_draft_cache.dart';
import 'package:ipmapp/features/dpr/logic/dpr_pdf.dart';
import 'package:ipmapp/features/dpr/models/dpr.dart';
import 'package:ipmapp/features/notifications/models/notification.dart';
import 'package:ipmapp/features/notifications/ui/notification_labels.dart';
import 'package:ipmapp/features/reports/logic/table_export.dart';
import 'package:ipmapp/features/reports/models/report.dart';
import 'package:ipmapp/features/transport/models/transport.dart';
import 'package:ipmapp/l10n/app_localizations_en.dart';

import '../../helpers/fake_dpr_repository.dart';
import '../../helpers/fake_notifications_repository.dart';
import '../../helpers/fake_reports_repository.dart';
import '../../helpers/fake_transport_repository.dart';

final _tableJson = {
  'title': 'Payments register',
  'subtitle': '01 Nov 2026 – 30 Nov 2026',
  'columns': ['Date', 'Party', 'Amount'],
  'rows': [
    ['01 Nov 2026', 'Steel House', '₹10,000'],
    ['05 Nov 2026', 'Mr Sharma', '₹1,18,000'],
  ],
  'totals': ['', 'Total', '₹1,28,000'],
};

Map<String, dynamic> _dprJson() => {
      'id': 'd1',
      'project_id': 'p1',
      'date': '2026-11-30',
      'status': 'draft',
      'manpower_note': 'Two masons late',
      'hindrances': 'Water leak at the shaft',
      'safety': 'Helmets checked',
      'tomorrow_note': 'Start tiling',
      'weather': 'Clear',
      'shared_with_client': false,
      'submitted_by_name': null,
      'submitted_at': null,
      'sections': {
        'manpower': {
          'planned': 4,
          'present': 3,
          'rows': [
            {'name': 'Ramesh', 'kind': 'worker', 'planned': true, 'day_type': 'present'},
            {'name': 'Mason', 'kind': 'worker', 'planned': true, 'day_type': 'absent'},
            {'name': 'Helper × 2', 'kind': 'chowk', 'planned': false, 'day_type': 'present'},
          ],
        },
        'work': [
          {'activity_code': '1.2', 'activity_name': 'Tiling', 'status': 'in_progress', 'progress_pct': 40, 'note': 'Half done',
            'author': 'Sunil', 'photo_count': 1},
        ],
        'received': [
          {'item': 'Cement', 'unit': 'bag', 'qty': 30, 'request_number': 7},
        ],
        'used': [
          {'id': 'm1', 'item': 'Cement', 'unit': 'bag', 'qty': 10, 'note': 'Plaster'},
        ],
        'issues': [
          {'title': 'Water leak', 'status': 'open', 'owner': 'Sunil', 'raised_today': true},
        ],
        'tomorrow': [
          {'name': 'Ramesh', 'kind': 'worker'},
        ],
        'transport': [
          {'number': 3, 'title': 'Concrete mixer', 'kind': 'machine', 'status': 'assigned'},
        ],
      },
    };

void main() {
  final l10n = AppLocalizationsEn();

  test('a report table round-trips into Excel with header, rows and totals', () {
    final t = ReportTable.fromJson(_tableJson);
    expect(t.columns, ['Date', 'Party', 'Amount']);
    final sheet = readXlsx(tableXlsx(t)).single;
    expect(sheet.rows.length, 4);
    expect(sheet.rows[0], ['Date', 'Party', 'Amount']);
    expect(sheet.rows[1], ['01 Nov 2026', 'Steel House', '₹10,000']);
    expect(sheet.rows[2][1], 'Mr Sharma');
    expect(sheet.rows[3], ['', 'Total', '₹1,28,000']);
  });

  test('a table without totals has no totals row', () {
    final t = ReportTable.fromJson({..._tableJson, 'totals': null});
    expect(t.totals, isNull);
    expect(readXlsx(tableXlsx(t)).single.rows.length, 3);
  });

  test('the table PDF and the DPR PDF are PDFs', () async {
    final t = ReportTable.fromJson(_tableJson);
    final a = await tablePdf(t, 'Acme Interiors');
    expect(ascii.decode(a.sublist(0, 4)), '%PDF');
    final d = Dpr.fromJson(_dprJson());
    final b = await dprPdf(l10n, d, 'Sharma Residence', 'Acme Interiors');
    expect(ascii.decode(b.sublist(0, 4)), '%PDF');
  });

  test('Dpr.fromJson reads the sections', () {
    final d = Dpr.fromJson(_dprJson());
    expect(d.sections.manpower.present, 3);
    expect(d.sections.manpower.planned, 4);
    expect(d.sections.manpower.rows, hasLength(3));
    expect(d.sections.work.single.progressPct, 40);
    expect(d.sections.work.single.photoCount, 1);
    expect(d.sections.received.single.qty, 30);
    expect(d.sections.used.single.id, 'm1');
    expect(d.sections.issues.single.raisedToday, isTrue);
    expect(d.sections.tomorrow.single.name, 'Ramesh');
    expect(d.sections.transport.single.number, 3);
    expect(d.status, DprStatus.draft);
    expect(d.date, DateTime(2026, 11, 30));
  });

  test('a new project-day has an empty header and no id', () {
    final d = Dpr.fromJson({..._dprJson(), 'id': null, 'manpower_note': null, 'hindrances': null});
    expect(d.id, isNull);
    expect(d.fields.manpowerNote, '');
  });

  test('the DPR draft cache keeps the five text fields per project-day', () async {
    final cache = MemoryDprDraftCache();
    const a = DprFields(manpowerNote: 'm', hindrances: 'h', safety: 's', tomorrowNote: 't', weather: 'w');
    await cache.write('p1', DateTime(2026, 11, 30), a);
    await cache.write('p1', DateTime(2026, 12, 1), const DprFields(weather: 'rain'));
    final back = await cache.read('p1', DateTime(2026, 11, 30));
    expect(back, a);
    expect((await cache.read('p1', DateTime(2026, 12, 1)))!.weather, 'rain');
    expect(await cache.read('p2', DateTime(2026, 11, 30)), isNull);
    expect(dprDraftKey('p1', DateTime(2026, 11, 30)), 'dpr:p1:2026-11-30');
    await cache.clear('p1', DateTime(2026, 11, 30));
    expect(await cache.read('p1', DateTime(2026, 11, 30)), isNull);
  });

  test('transport enums map from the database', () {
    expect(TransportStatus.fromDb('in_progress'), TransportStatus.inProgress);
    expect(TransportStatus.fromDb('pending_approval'), TransportStatus.pendingApproval);
    expect(TransportKind.fromDb('machine'), TransportKind.machine);
    final r = TransportRequest.fromJson({
      'id': 't1', 'firm_id': 'f1', 'number': 1, 'project_id': 'p1', 'project_name': 'Sharma', 'kind': 'machine',
      'status': 'assigned', 'title': 'Concrete mixer', 'needed_on': '2026-12-02', 'days': 2, 'requested_by': 'u1',
      'vendor_id': 'v1', 'vendor_name': 'Steel House', 'amount_paise': 300000, 'pickup_photos': <String>[],
      'drop_photos': null, 'created_at': '2026-12-01T05:00:00Z', 'mine': true,
    });
    expect(r.numberLabel, 'TM-0001');
    expect(r.days, 2);
    expect(r.amountPaise, 300000);
    expect(r.dropPhotos, isEmpty);
  });

  test('every alert kind has a label', () {
    for (final k in AlertKind.values) {
      expect(alertKindLabel(l10n, k), isNotEmpty);
      expect(AlertKind.fromDb(k.db), k);
    }
  });

  test('the dashboard reads present sections and leaves the rest null', () {
    final d = Dashboard.fromJson({
      'site': {
        'today_plan': [{'project_id': 'p1', 'project': 'Sharma', 'name': 'Ramesh', 'kind': 'worker'}],
        'attendance': {'planned': 4, 'present': 3},
        'open_issues': [{'project_id': 'p1', 'project': 'Sharma', 'id': 'i1', 'title': 'Leak', 'days_open': 2}],
      },
      'pm': {
        'projects': [{'id': 'p1', 'name': 'Sharma', 'health': 'red', 'pct': 40, 'budget_paise': null, 'spent_paise': null}],
        'slipping': [],
        'approvals': {'material_requests': 1, 'transport_requests': 2, 'expenses': 0, 'contractor_requests': 0},
      },
    });
    expect(d.owner, isNull);
    expect(d.accounts, isNull);
    expect(d.site!.present, 3);
    expect(d.site!.openIssues.single.daysOpen, 2);
    expect(d.pm!.approvals.transportRequests, 2);
    expect(d.pm!.projects.single.budgetPaise, isNull);
  });

  test('a schedule serialises for upsert', () {
    final s = ReportSchedule.fromJson({
      'id': 's1', 'kind': 'project_summary', 'frequency': 'weekly', 'project_id': null,
      'recipients': ['a@x.in'], 'send_hour': 7, 'active': true, 'created_at': '2026-12-01T05:00:00Z',
    });
    expect(s.kind, ReportKind.projectSummary);
    expect(s.toJson(), {
      'id': 's1', 'kind': 'project_summary', 'frequency': 'weekly', 'project_id': null,
      'recipients': ['a@x.in'], 'send_hour': 7, 'active': true,
    });
  });

  test('the fakes record calls', () async {
    final t = FakeTransportRepository();
    await t.submitTransportRequest('t1');
    t.results['createTransportRequest'] = () => Future.value('t2');
    expect(await t.createTransportRequest('p1', {'kind': 'machine'}), 't2');
    expect(await t.uploadTransportPhoto('f1', 't1', Uint8List(1)), startsWith('f1/transport/t1/'));
    expect(t.count('submitTransportRequest'), 1);
    expect(t.last('createTransportRequest'), ['p1', {'kind': 'machine'}]);

    final d = FakeDprRepository();
    await d.submitDpr('p1', DateTime(2026, 11, 30));
    expect(d.count('submitDpr'), 1);

    final n = FakeNotificationsRepository();
    await n.markAllRead('f1');
    n.unread.add(2);
    expect(await n.unreadStream('f1').first, 2);
    expect(n.count('markAllRead'), 1);

    final r = FakeReportsRepository();
    await r.deleteReportSchedule('s1');
    expect(r.last('deleteReportSchedule'), ['s1']);
  });
}
