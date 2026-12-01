import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/errors/app_error.dart';
import 'package:ipmapp/features/accounts/state/accounts_providers.dart' show currentUserIdProvider;
import 'package:ipmapp/features/dpr/data/dpr_repository.dart';
import 'package:ipmapp/features/dpr/logic/dpr_draft_cache.dart';
import 'package:ipmapp/features/dpr/models/dpr.dart';
import 'package:ipmapp/features/dpr/ui/dpr_page.dart';
import 'package:ipmapp/features/materials/models/stock.dart';
import 'package:ipmapp/features/materials/state/materials_providers.dart';
import 'package:ipmapp/features/materials/ui/materials_labels.dart';
import 'package:ipmapp/l10n/app_localizations_en.dart';
import 'package:ipmapp/features/projects/data/projects_repository.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:ipmapp/features/transport/data/transport_repository.dart';
import 'package:ipmapp/features/transport/models/transport.dart';
import 'package:ipmapp/features/transport/ui/transport_detail_page.dart';
import 'package:ipmapp/features/transport/ui/transport_edit_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_dpr_repository.dart';
import '../../helpers/fake_projects_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_transport_repository.dart';
import '../../helpers/pump_app.dart';

class _Pickers extends Pickers {
  final saved = <String>[];

  @override
  Future<List<PickedFile>> photos({bool camera = false, int max = 10, double maxWidth = 1920, int quality = 80}) async =>
      [PickedFile(name: 'proof.jpg', bytes: Uint8List.fromList([1]), mime: 'image/jpeg')];

  @override
  Future<bool> saveFile(String fileName, Uint8List bytes, String mimeType) async {
    saved.add(fileName);
    return true;
  }
}

TransportRequest _request({TransportStatus status = TransportStatus.assigned, String? riderId = 'u-rider'}) =>
    TransportRequest.fromJson({
      'id': 't1', 'firm_id': 'f1', 'number': 1, 'project_id': 'p1', 'project_name': 'Sharma Residence',
      'kind': 'machine', 'status': status.db, 'title': 'Concrete mixer', 'needed_on': '2026-12-02', 'days': 2,
      'requested_by': 'u-sunil', 'requested_by_name': 'Sunil', 'vendor_id': 'v1', 'vendor_name': 'Steel House',
      'rider_id': riderId, 'rider_name': riderId == null ? null : 'Raju', 'amount_paise': 300000,
      'created_at': '2026-12-01T05:00:00Z', 'mine': false,
    });

final _day = dateOnly(DateTime.now().subtract(const Duration(days: 1)));

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

Dpr _dpr({String status = 'draft'}) => Dpr.fromJson({
      'id': 'd1', 'project_id': 'p1', 'date': dbDay(_day), 'status': status,
      'manpower_note': null, 'hindrances': 'Rain in the morning', 'safety': null, 'tomorrow_note': null, 'weather': null,
      'shared_with_client': false,
      'submitted_by_name': status == 'submitted' ? 'Sunil' : null,
      'submitted_at': status == 'submitted' ? '2026-12-01T12:00:00Z' : null,
      'sections': {
        'manpower': {
          'planned': 4,
          'present': 3,
          'rows': [
            {'name': 'Ramesh', 'kind': 'worker', 'planned': true, 'day_type': 'present'},
          ],
        },
        'work': [
          {'activity_code': '3', 'activity_name': 'Tiling', 'status': 'in_progress', 'progress_pct': 40, 'note': null,
            'author': 'Sunil', 'photo_count': 1},
        ],
        'received': [
          {'item': 'Cement', 'unit': 'bag', 'qty': 30, 'request_number': 7},
        ],
        'used': [],
        'issues': [
          {'title': 'Water leak', 'status': 'open', 'owner': 'Sunil', 'raised_today': true},
        ],
        'tomorrow': [],
        'transport': [],
      },
    });

Future<FakeTransportRepository> _pumpTransport(WidgetTester tester, String initial,
    {Set<String> permissions = const {}, String? me, TransportRequest? request}) async {
  final repo = FakeTransportRepository();
  repo.results['createTransportRequest'] = () => Future.value('t9');
  if (request != null) repo.results['listTransportRequests'] = () => Future.value([request]);
  await pumpRouted(tester,
      initial: initial,
      routes: [
        GoRoute(
            path: '/transport/new',
            builder: (_, s) => TransportEditPage(projectId: s.uri.queryParameters['project'])),
        GoRoute(path: '/transport/:id', builder: (_, s) => TransportDetailPage(requestId: s.pathParameters['id']!)),
        stubRoute('/transport/:id/edit'),
      ],
      overrides: [
        ...signedInOverrides(permissions: permissions),
        transportRepositoryProvider.overrideWithValue(repo),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        pickersProvider.overrideWithValue(_Pickers()),
        currentUserIdProvider.overrideWithValue(me),
      ]);
  return repo;
}

Future<(FakeDprRepository, _Pickers)> _pumpDpr(WidgetTester tester,
    {Dpr? dpr, DprDraftCache? cache, FakeDprRepository? repo}) async {
  repo ??= FakeDprRepository();
  final d = dpr ?? _dpr();
  repo.results['getDpr'] = () => Future.value(d);
  repo.results['saveDpr'] ??= () => Future.value('d1');
  repo.results['recordMaterialUse'] = () => Future.value('m1');
  final pickers = _Pickers();
  await pumpRouted(tester,
      initial: '/dpr?project=p1&date=${dbDay(_day)}',
      size: const Size(800, 3200),
      routes: [
        GoRoute(
            path: '/dpr',
            builder: (_, s) => DprPage(
                projectId: s.uri.queryParameters['project']!, date: DateTime.parse(s.uri.queryParameters['date']!))),
        stubRoute('/projects/:id'),
      ],
      overrides: [
        ...signedInOverrides(permissions: const {'dpr.submit', 'approvals.approve'}),
        dprRepositoryProvider.overrideWithValue(repo),
        dprDraftCacheProvider.overrideWithValue(cache ?? MemoryDprDraftCache()),
        projectsRepositoryProvider.overrideWithValue(FakeProjectsRepository()),
        stockLevelsProvider.overrideWith((ref, loc) async =>
            const [StockLevel(itemId: 'i1', name: 'Cement', unit: 'bag', qty: 30, low: false)]),
        pickersProvider.overrideWithValue(pickers),
      ]);
  return (repo, pickers);
}

void main() {
  testWidgets('a machine request shows Days, hides From/To, and saves kind and days', (tester) async {
    final repo = await _pumpTransport(tester, '/transport/new?project=p1');
    expect(find.byKey(const Key('transport.from')), findsOneWidget);
    await tester.tap(find.byKey(const Key('transport.kind.machine')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('transport.days')), findsOneWidget);
    expect(find.byKey(const Key('transport.from')), findsNothing);
    expect(find.byKey(const Key('transport.to')), findsNothing);
    await tester.enterText(find.byKey(const Key('transport.title')), 'Concrete mixer');
    await tester.enterText(find.byKey(const Key('transport.days')), '2');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transport.save')));
    await tester.pumpAndSettle();
    final args = repo.last('createTransportRequest');
    expect(args[0], 'p1');
    final p = args[1] as Map<String, dynamic>;
    expect(p['kind'], 'machine');
    expect(p['days'], 2);
    expect(p['from_location'], isNull);
    expect(repo.count('submitTransportRequest'), 0);
  });

  testWidgets('the rider picks up with a photo: upload first, then start', (tester) async {
    final repo = await _pumpTransport(tester, '/transport/t1', me: 'u-rider', request: _request());
    await tester.tap(find.byKey(const Key('transport.pickup')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('photos.save'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('photos.add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('photos.save')));
    await tester.pumpAndSettle();
    expect(repo.count('uploadTransportPhoto'), 1);
    final started = repo.last('startTransport');
    expect(started[0], 't1');
    expect((started[1] as List).single, startsWith('f1/transport/t1/'));
    expect(repo.order.indexOf('uploadTransportPhoto'), lessThan(repo.order.indexOf('startTransport')));
  });

  testWidgets('someone else on an assigned request gets no Picked up', (tester) async {
    await _pumpTransport(tester, '/transport/t1', me: 'u-other', request: _request());
    expect(find.byKey(const Key('transport.pickup')), findsNothing);
  });

  testWidgets('an approver sees Approve and Reject on a pending request', (tester) async {
    final repo = await _pumpTransport(tester, '/transport/t1',
        permissions: const {'approvals.approve'}, me: 'u-ravi', request: _request(status: TransportStatus.pendingApproval));
    expect(find.byKey(const Key('transport.approve')), findsOneWidget);
    expect(find.byKey(const Key('transport.reject')), findsOneWidget);
    await tester.tap(find.byKey(const Key('transport.approve')));
    await tester.pumpAndSettle();
    expect(repo.last('decideTransportRequest'), ['t1', true, null]);
  });

  testWidgets('a site engineer sees no Approve on a pending request', (tester) async {
    await _pumpTransport(tester, '/transport/t1',
        me: 'u-sunil', request: _request(status: TransportStatus.pendingApproval));
    expect(find.byKey(const Key('transport.approve')), findsNothing);
    expect(find.byKey(const Key('transport.reject')), findsNothing);
  });

  testWidgets('the DPR shows planned and present, work, received and issues', (tester) async {
    await _pumpDpr(tester);
    expect(find.text('Planned 4 · Present 3'), findsOneWidget);
    expect(find.text('3 Tiling'), findsOneWidget);
    expect(find.text('Cement'), findsOneWidget);
    expect(find.text('Water leak (new today)'), findsOneWidget);
    expect(find.text('Rain in the morning'), findsOneWidget); // the hindrances field, filled
  });

  testWidgets('material use records 10, and a stock shortfall shows the Stage 3 message', (tester) async {
    final (repo, _) = await _pumpDpr(tester);
    await tester.tap(find.byKey(const Key('dpr.use.item')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cement (30 bag)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dpr.use.qty')), '10');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dpr.use.add')));
    await tester.pumpAndSettle();
    expect(repo.last('recordMaterialUse'), ['p1', _day, 'i1', 10.0, null]);

    repo.failNext['recordMaterialUse'] = const PostgrestException(message: 'insufficient_stock');
    await tester.tap(find.byKey(const Key('dpr.use.item')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cement (30 bag)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dpr.use.qty')), '40');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dpr.use.add')));
    await tester.pumpAndSettle();
    expect(find.text('Not enough stock at Sharma Residence for that.'), findsOneWidget);
  });

  testWidgets('submit asks first, saves the fields, then submits', (tester) async {
    final (repo, _) = await _pumpDpr(tester);
    await tester.enterText(find.byKey(const Key('dpr.safety')), 'Helmets checked');
    await tester.tap(find.byKey(const Key('dpr.submit')));
    await tester.pumpAndSettle();
    expect(repo.count('submitDpr'), 0);
    await tester.tap(find.byKey(const Key('dpr.submit.confirm')));
    await tester.pumpAndSettle();
    expect((repo.last('saveDpr')[2] as DprFields).safety, 'Helmets checked');
    expect(repo.last('submitDpr'), ['p1', _day]);
    expect(repo.order.indexOf('saveDpr'), lessThan(repo.order.indexOf('submitDpr')));
  });

  testWidgets('a submitted DPR has no text fields and says who submitted it', (tester) async {
    await _pumpDpr(tester, dpr: _dpr(status: 'submitted'));
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Submitted by Sunil'), findsOneWidget);
    expect(find.byKey(const Key('dpr.reopen')), findsOneWidget);
  });

  testWidgets('offline save keeps the draft on the phone and pre-fills it next time', (tester) async {
    final cache = MemoryDprDraftCache();
    final repo = FakeDprRepository()..failNext['saveDpr'] = const AppException(AppErrorCode.network);
    await _pumpDpr(tester, cache: cache, repo: repo);
    await tester.enterText(find.byKey(const Key('dpr.weather')), 'Heavy rain');
    await tester.tap(find.byKey(const Key('dpr.save')));
    await tester.pumpAndSettle();
    expect(find.text('Saved on this phone'), findsWidgets);
    expect((await cache.read('p1', _day))!.weather, 'Heavy rain');

    await tester.pumpWidget(const SizedBox());
    await _pumpDpr(tester, cache: cache);
    expect(find.text('Heavy rain'), findsOneWidget);
  });

  testWidgets('the PDF button saves a .pdf', (tester) async {
    final (_, pickers) = await _pumpDpr(tester);
    await tester.tap(find.byKey(const Key('dpr.pdf')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(pickers.saved.single, endsWith('.pdf'));
  });

  // Review fixes
  test('a stock timeline row for DPR material use reads as consumption', () {
    final e = TimelineEntry.fromJson(
        {'at': '2026-12-01T06:30:00Z', 'kind': 'consumption', 'qty': -10, 'balance': 20, 'reason': 'Plaster'});
    expect(e.kind, StockMoveKind.consumption);
    expect(moveKindLabel(AppLocalizationsEn(), e.kind), 'Used on site');
    expect(StockMoveKind.fromDb('some_future_kind'), StockMoveKind.adjustment);
  });

  testWidgets('a draft kept on the phone is saved when the DPR opens with a connection', (tester) async {
    final cache = MemoryDprDraftCache();
    await cache.write('p1', _day, const DprFields(weather: 'Heavy rain', safety: 'Nets up'));
    final (repo, _) = await _pumpDpr(tester, cache: cache);
    final saved = repo.last('saveDpr');
    expect(saved[0], 'p1');
    expect((saved[2] as DprFields).weather, 'Heavy rain');
    expect(await cache.read('p1', _day), isNull);
    expect(find.text('Heavy rain'), findsOneWidget);
  });
}
