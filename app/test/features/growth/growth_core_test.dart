import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/import/csv.dart';
import 'package:ipmapp/features/approvals/models/approval.dart';
import 'package:ipmapp/features/crm/logic/whatsapp.dart';
import 'package:ipmapp/features/crm/models/lead.dart';
import 'package:ipmapp/features/notifications/models/notification.dart';
import 'package:ipmapp/features/notifications/ui/notification_labels.dart';
import 'package:ipmapp/features/portal/models/portal.dart';
import 'package:ipmapp/l10n/app_localizations_en.dart';

import '../../helpers/fake_approvals_repository.dart';
import '../../helpers/fake_crm_repository.dart';
import '../../helpers/fake_portal_repository.dart';

void main() {
  group('csv', () {
    const text = 'name,phone\r\n"Kapoor, Mrs","98200 12345"\n"He said ""hi""",1\n';

    test('parses quotes, commas and doubled quotes', () {
      final rows = parseCsv(text);
      expect(rows, [
        ['name', 'phone'],
        ['Kapoor, Mrs', '98200 12345'],
        ['He said "hi"', '1'],
      ]);
    });

    test('round-trips through toCsv', () => expect(parseCsv(toCsv(parseCsv(text))), parseCsv(text)));

    test('keeps a newline inside quotes and strips a BOM', () {
      expect(parseCsv('﻿a,"b\nc"\n'), [
        ['a', 'b\nc'],
      ]);
    });

    test('csvSheet pads rows for the mapping page', () {
      final s = csvSheet('leads.csv', 'a,b,c\n1\n');
      expect(s.rows[1], ['1', '', '']);
    });
  });

  test('WhatsApp link and template', () {
    expect(whatsappLink('+919820012345', 'Hi Mrs Kapoor & co').toString(),
        'https://wa.me/919820012345?text=Hi%20Mrs%20Kapoor%20%26%20co');
    expect(fillTemplate('Hi {name}, {firm} here', name: 'Asha', firm: 'Mehta'), 'Hi Asha, Mehta here');
  });

  test('Lead.fromJson', () {
    final l = Lead.fromJson({
      'id': 'l1', 'firm_id': 'f1', 'name': 'Mrs Kapoor', 'phone': '+919820012345', 'stage': 'quotation_sent',
      'tags': ['3BHK', 'Juhu'], 'next_follow_up': '2026-12-03', 'created_at': '2026-12-01T05:00:00Z', 'calls': 2,
      'last_call': {'outcome': 'no_answer', 'at': '2026-12-01T06:00:00Z', 'note': null},
    });
    expect(l.stage, LeadStage.quotationSent);
    expect(l.tags, ['3BHK', 'Juhu']);
    expect(l.lastCall!.outcome, CallOutcome.noAnswer);
    expect(l.nextFollowUp, DateTime(2026, 12, 3));
    expect(LeadStage.flow, hasLength(6));
    final r = ImportResult.fromJson({
      'inserted': 1,
      'duplicates': [
        {'row': 1, 'phone': '+919820012345'},
      ],
      'invalid': [2],
    });
    expect(r.duplicates.single.row, 1);
    expect(r.invalid, [2]);
  });

  test('ApprovalItem groups options by revision', () {
    final i = ApprovalItem.fromJson({
      'id': 'a1', 'project_id': 'p1', 'title': 'Kitchen laminate', 'room': 'Kitchen', 'category': 'laminate', 'status': 'pending',
      'revision': 2, 'blocks_activities': true, 'activity_ids': ['x'], 'overdue': false, 'created_at': '2026-12-01T05:00:00Z',
      'options': [
        {'id': 'o1', 'revision': 1, 'label': 'Oak', 'position': 1, 'files': []},
        {'id': 'o2', 'revision': 1, 'label': 'Walnut', 'position': 2, 'price_diff_paise': 450000,
          'files': [{'path': 'f/p/a.pdf', 'name': 'a.pdf', 'mime': 'application/pdf'}]},
        {'id': 'o3', 'revision': 2, 'label': 'Wenge', 'position': 1, 'files': []},
      ],
      'responses': [
        {'revision': 1, 'option_id': null, 'response': 'changes', 'comment': 'Darker', 'by_name': 'Cleo', 'created_at': '2026-12-01T07:00:00Z'},
      ],
    });
    expect(i.optionsFor(1), hasLength(2));
    expect(i.optionsFor(2).single.label, 'Wenge');
    expect(i.optionsFor(1)[1].files.single.isPdf, isTrue);
    expect(i.responses.single.kind, ApprovalResponseKind.changes);
    expect(i.category, ApprovalCategory.laminate);
    expect(i.locked, isFalse);
  });

  test('PortalProject.fromJson', () {
    final p = PortalProject.fromJson({
      'project': {'id': 'p1', 'name': 'Sharma Residence', 'status': 'active', 'start_date': '2026-11-01', 'pct': 40, 'firm_name': 'Mehta'},
      'phases': [
        {'name': 'Design', 'pct': 100, 'activities': [
          {'code': '1', 'name': 'Site survey', 'status': 'done', 'planned_start': '2026-11-01', 'planned_end': '2026-11-02'},
        ]},
      ],
      'upcoming': [],
      'photos': [{'path': 'f/projects/p1/a.jpg', 'caption': null, 'created_at': '2026-12-01T05:00:00Z'}],
      'reports': [{'id': 'd1', 'date': '2026-11-30'}],
      'money': {'invoices': [], 'receipts': [], 'balance_due_paise': 5620000},
      'variations': [],
      'snags': [],
      'signoffs': {'snag_list': {'accepted': true, 'comment': null, 'at': '2026-12-01T05:00:00Z', 'by_name': 'Cleo'}, 'handover': null},
      'open_snags': 0,
      'approvals': [],
      'comments': [],
    });
    expect(p.money.balanceDuePaise, 5620000);
    expect(p.snagSignoff!.accepted, isTrue);
    expect(p.handoverSignoff, isNull);
    expect(p.phases.single.activities.single.name, 'Site survey');
    expect(p.reports.single.date, DateTime(2026, 11, 30));
  });

  test('alert kinds: the new ones parse and have labels; an unknown kind does not throw', () {
    final l10n = AppLocalizationsEn();
    expect(AlertKind.fromDb('approval_overdue'), AlertKind.approvalOverdue);
    for (final k in AlertKind.values) {
      expect(alertKindLabel(l10n, k), isNotEmpty);
    }
    expect(() => AlertKind.fromDb('something_new'), returnsNormally);
  });

  test('the fakes record calls', () async {
    final c = FakeCrmRepository();
    await c.setLeadStage('l1', LeadStage.lost, 'Budget');
    expect(c.last('setLeadStage'), ['l1', LeadStage.lost, 'Budget']);
    final a = FakeApprovalsRepository();
    expect(await a.uploadOptionFile('f1', 'p1', 'a1', 'oak.jpg', Uint8List(1), 'image/jpeg'), startsWith('f1/projects/p1/approvals/a1/'));
    await a.sendApproval('a1');
    expect(a.count('sendApproval'), 1);
    final p = FakePortalRepository()..results['clientSignoff'] = () => Future.value('s1');
    await p.clientSignoff('p1', SignoffKind.handover, true, null);
    expect(p.last('clientSignoff'), ['p1', SignoffKind.handover, true, null]);
  });
}
