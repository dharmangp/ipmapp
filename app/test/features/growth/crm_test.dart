import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/core/import/xlsx_import.dart';
import 'package:ipmapp/core/launcher.dart';
import 'package:ipmapp/features/crm/data/crm_repository.dart';
import 'package:ipmapp/features/crm/models/lead.dart';
import 'package:ipmapp/features/crm/ui/lead_detail_page.dart';
import 'package:ipmapp/features/crm/ui/lead_edit_page.dart';
import 'package:ipmapp/features/crm/ui/lead_import_page.dart';
import 'package:ipmapp/features/crm/ui/leads_page.dart';
import 'package:ipmapp/features/labour/models/labour.dart' show dbDay;
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_crm_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

DateTime _day(int offset) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day + offset);
}

Lead _lead({DateTime? followUp, LeadStage stage = LeadStage.contacted}) => Lead.fromJson({
      'id': 'l1', 'firm_id': 'f1', 'name': 'Mrs Kapoor', 'phone': '+919820012345', 'stage': stage.db, 'tags': ['3BHK'],
      'next_follow_up': followUp == null ? null : dbDay(followUp), 'created_at': '2026-12-01T05:00:00Z', 'calls': 1,
      'last_call': {'outcome': 'no_answer', 'at': '2026-12-01T06:00:00Z'},
    });

class _Pickers extends Pickers {
  _Pickers([this.csv]);

  final String? csv;
  final saved = <String>[];

  @override
  Future<PickedFile?> document() async =>
      csv == null ? null : PickedFile(name: 'leads.csv', bytes: Uint8List.fromList(utf8.encode(csv!)), mime: 'text/csv');

  @override
  Future<bool> saveFile(String fileName, Uint8List bytes, String mimeType) async {
    saved.add(fileName);
    return true;
  }
}

Future<(FakeCrmRepository, _Pickers, List<Uri>)> _pump(WidgetTester tester, String initial, {String? csv, Lead? lead}) async {
  final repo = FakeCrmRepository();
  final l = lead ?? _lead(followUp: _day(-1));
  repo.results['listLeads'] = () => Future.value([l]);
  repo.results['getLead'] = () => Future.value(l);
  repo.results['exportLeads'] = () => Future.value([l]);
  repo.results['listLeadCalls'] = () => Future.value(<LeadCall>[]);
  repo.results['listMessageTemplates'] =
      () => Future.value([const MessageTemplate(id: 't1', name: 'Intro', body: 'Hi {name}, {firm} here')]);
  repo.results['logLeadCall'] = () => Future.value('c1');
  repo.results['convertLead'] = () => Future.value('p9');
  repo.results['upsertLead'] = () => Future.value('l2');
  repo.results['importLeads'] = () => Future.value(ImportResult.fromJson({
        'inserted': 1,
        'duplicates': [
          {'row': 1, 'phone': '+919820012345'},
        ],
        'invalid': [2],
      }));
  final pickers = _Pickers(csv);
  final launched = <Uri>[];
  await pumpRouted(tester,
      initial: initial,
      size: const Size(900, 1600),
      routes: [
        GoRoute(path: '/leads', builder: (_, s) => LeadsPage(view: s.uri.queryParameters['view'])),
        GoRoute(path: '/leads/new', builder: (_, _) => const LeadEditPage()),
        GoRoute(path: '/leads/import', builder: (_, _) => const LeadImportPage()),
        GoRoute(path: '/leads/:id', builder: (_, s) => LeadDetailPage(leadId: s.pathParameters['id']!)),
        stubRoute('/leads/:id/edit'),
        stubRoute('/projects/:id'),
      ],
      overrides: [
        ...signedInOverrides(permissions: const {'leads.manage', 'projects.create'}),
        crmRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        pickersProvider.overrideWithValue(pickers),
        importMappingStoreProvider.overrideWithValue(MemoryMappingStore()),
        urlLauncherProvider.overrideWithValue((uri) async {
          launched.add(uri);
          return true;
        }),
      ]);
  return (repo, pickers, launched);
}

void main() {
  testWidgets('an overdue follow-up shows in red', (tester) async {
    await _pump(tester, '/leads?view=overdue');
    final t = tester.widget<Text>(find.byKey(const Key('lead.followUp.l1')));
    expect(t.style?.color, Theme.of(tester.element(find.byType(LeadsPage))).colorScheme.error);
  });

  testWidgets('log a call with an outcome, note and next follow-up', (tester) async {
    final (repo, _, _) = await _pump(tester, '/leads/l1');
    await tester.tap(find.byKey(const Key('lead.logCall')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('call.outcome.connected')));
    await tester.enterText(find.byKey(const Key('call.note')), 'Wants 3BHK');
    await tester.enterText(find.byKey(const Key('call.next')), dbDay(_day(1)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('call.save')));
    await tester.pumpAndSettle();
    expect(repo.last('logLeadCall'), ['l1', CallOutcome.connected, 'Wants 3BHK', _day(1)]);
  });

  testWidgets('marking a lead lost needs a reason', (tester) async {
    await _pump(tester, '/leads/l1');
    await tester.tap(find.byKey(const Key('lead.stage.lost')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('stage.confirm'))).onPressed, isNull);
  });

  testWidgets('WhatsApp opens wa.me with the filled template', (tester) async {
    final (_, _, launched) = await _pump(tester, '/leads/l1');
    await tester.tap(find.byKey(const Key('lead.whatsapp')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('template.t1')));
    await tester.pumpAndSettle();
    expect(launched.single.toString(), 'https://wa.me/919820012345?text=Hi%20Mrs%20Kapoor%2C%20Mehta%20Interiors%20here');
  });

  testWidgets('convert to project opens the new project', (tester) async {
    final (repo, _, _) = await _pump(tester, '/leads/l1');
    await tester.tap(find.byKey(const Key('lead.convert')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('convert.address')), 'Juhu, Mumbai');
    await tester.tap(find.byKey(const Key('convert.confirm')));
    await tester.pumpAndSettle();
    final args = repo.last('convertLead');
    expect(args[0], 'l1');
    expect((args[1] as Map)['site_address'], 'Juhu, Mumbai');
    expect(find.text('route:/projects/p9'), findsOneWidget);
  });

  testWidgets('import a CSV through the column mapping', (tester) async {
    final (repo, _, _) = await _pump(tester, '/leads/import',
        csv: 'Name,Mobile\nMr Shah,9876543210\nAgain,+919820012345\nNo phone,\n');
    await tester.tap(find.byKey(const Key('import.pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('import.confirm')));
    await tester.pumpAndSettle();
    final rows = repo.last('importLeads')[1] as List;
    expect(rows, hasLength(3));
    expect((rows.first as Map)['phone'], '9876543210');
    expect(find.text('1 added · 1 duplicates · 1 skipped'), findsOneWidget);
  });

  testWidgets('export saves a CSV', (tester) async {
    final (_, pickers, _) = await _pump(tester, '/leads?view=all');
    await tester.tap(find.byKey(const Key('leads.export')));
    await tester.pumpAndSettle();
    expect(pickers.saved.single, matches(RegExp(r'^leads-\d{4}-\d{2}-\d{2}\.csv$')));
  });

  testWidgets('a duplicate phone shows its message', (tester) async {
    final (repo, _, _) = await _pump(tester, '/leads/new');
    repo.failNext['upsertLead'] = const PostgrestException(message: 'duplicate_lead');
    await tester.enterText(find.byKey(const Key('lead.name')), 'Dup');
    await tester.enterText(find.byKey(const Key('lead.phone')), '9820012345');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lead.save')));
    await tester.pumpAndSettle();
    expect(find.text('A lead with this phone number already exists.'), findsOneWidget);
    expect(appErrorFrom(const PostgrestException(message: 'duplicate_lead')), AppErrorCode.duplicateLead);
  });
}
