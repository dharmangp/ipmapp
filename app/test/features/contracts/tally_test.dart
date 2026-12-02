import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/accounts/data/accounts_repository.dart';
import 'package:ipmapp/features/accounts/ui/money_hub_page.dart';
import 'package:ipmapp/features/projects/logic/pickers.dart';
import 'package:ipmapp/features/tally/data/tally_repository.dart';
import 'package:ipmapp/features/tally/models/tally.dart';
import 'package:ipmapp/features/tally/ui/tally_ledgers_page.dart';
import 'package:ipmapp/features/tally/ui/tally_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_accounts_repository.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_tally_repository.dart';
import '../../helpers/pump_app.dart';

class _Pickers extends Pickers {
  final saved = <String, Uint8List>{};

  @override
  Future<bool> saveFile(String fileName, Uint8List bytes, String mimeType) async {
    saved[fileName] = bytes;
    return true;
  }
}

TallyData _data({int vouchers = 2}) => TallyData.fromJson({
      'company': 'Mehta Interiors',
      'vouchers': [
        for (var i = 0; i < vouchers; i++)
          {
            'source_table': 'purchase_bills', 'source_id': 'b$i', 'date': '2026-11-10', 'number': 'A-$i',
            'entries': [
              {'ledger': 'Material', 'group': 'Purchase Accounts', 'amount_paise': 1000},
              {'ledger': 'Shree Traders', 'group': 'Sundry Creditors', 'amount_paise': -1000},
            ],
          },
      ],
      'ledgers': [
        {'name': 'Material', 'group': 'Purchase Accounts'},
        {'name': 'Shree Traders', 'group': 'Sundry Creditors'},
      ],
      'unmapped': [
        {'kind': 'vendor', 'source_id': 'v1', 'name': 'Shree Traders'},
      ],
    });

Future<(FakeTallyRepository, _Pickers)> _pump(WidgetTester tester, String initial, {int vouchers = 2}) async {
  final repo = FakeTallyRepository();
  repo.results['tallyVouchers'] = () => Future.value(_data(vouchers: vouchers));
  repo.results['listTallyExports'] = () => Future.value(<TallyExportLog>[]);
  repo.results['recordTallyExport'] = () => Future.value((logged: 2, skipped: 0));
  repo.results['listTallyLedgers'] = () => Future.value([
        const TallyLedger(kind: 'vendor', sourceId: 'v1', defaultName: 'Shree Traders', group: 'Sundry Creditors'),
        const TallyLedger(kind: 'bank', defaultName: 'Bank', group: 'Bank Accounts'),
      ]);
  final pickers = _Pickers();
  await pumpRouted(tester,
      initial: initial,
      size: const Size(1000, 1600),
      routes: [
        GoRoute(path: '/money/tally', builder: (_, _) => const TallyPage()),
        GoRoute(path: '/money/tally/ledgers', builder: (_, _) => const TallyLedgersPage()),
      ],
      overrides: [
        ...signedInOverrides(permissions: const {'accounts.manage'}),
        tallyRepositoryProvider.overrideWithValue(repo),
        pickersProvider.overrideWithValue(pickers),
      ]);
  return (repo, pickers);
}

void main() {
  testWidgets('purchase preview counts vouchers and unmapped ledgers; export saves XML and logs it', (tester) async {
    final (repo, pickers) = await _pump(tester, '/money/tally');
    await tester.tap(find.byKey(const Key('tally.type.purchase')));
    await tester.pumpAndSettle();
    final args = repo.last('tallyVouchers');
    expect(args[0], 'f1');
    expect(args[1], TallyVoucherType.purchase);
    expect(args[4], false);
    expect(find.text('2 vouchers'), findsOneWidget);
    expect(find.text('1 ledger not mapped'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tally.export')));
    await tester.pumpAndSettle();
    final name = pickers.saved.keys.single;
    expect(name, startsWith('tally-purchase-'));
    expect(name, endsWith('.xml'));
    expect(utf8.decode(pickers.saved[name]!), contains('<VOUCHER VCHTYPE="Purchase"'));
    expect((repo.last('recordTallyExport')[4] as List), hasLength(2));
  });

  testWidgets('nothing to export disables Export', (tester) async {
    await _pump(tester, '/money/tally', vouchers: 0);
    expect(tester.widget<FilledButton>(find.byKey(const Key('tally.export'))).onPressed, isNull);
  });

  testWidgets('a ledger name is mapped from the ledgers page', (tester) async {
    final (repo, _) = await _pump(tester, '/money/tally/ledgers');
    await tester.enterText(find.byKey(const Key('ledger.vendor.v1')), 'Shree Traders (Creditor)');
    await tester.tap(find.byKey(const Key('ledger.save.vendor.v1')));
    await tester.pumpAndSettle();
    expect(repo.last('setTallyLedger'), ['f1', 'vendor', 'v1', 'Shree Traders (Creditor)']);
  });

  testWidgets('the Money hub offers Tally only with accounts rights', (tester) async {
    Future<void> pumpHub(Set<String> perms) => pumpRouted(tester,
        initial: '/money',
        routes: [GoRoute(path: '/money', builder: (_, _) => const Scaffold(body: MoneyHubPage())), stubRoute('/money/tally')],
        overrides: [
          ...signedInOverrides(permissions: perms),
          accountsRepositoryProvider.overrideWithValue(FakeAccountsRepository()),
        ]);
    await pumpHub(const {'accounts.manage'});
    expect(find.byKey(const Key('money.tally')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await pumpHub(const {'expenses.submit'});
    expect(find.byKey(const Key('money.tally')), findsNothing);
  });
}
