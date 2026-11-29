import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/features/firm/models/firm_status_summary.dart';
import 'package:ipmapp/features/owner_console/data/owner_console_repository.dart';
import 'package:ipmapp/features/owner_console/ui/owner_firm_detail_page.dart';
import 'package:ipmapp/features/owner_console/ui/owner_firms_page.dart';
import 'package:ipmapp/features/owner_console/ui/platform_settings_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_owner_console_repository.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeOwnerConsoleRepository repo;

  setUp(() => repo = FakeOwnerConsoleRepository());

  Future<void> pumpPage(WidgetTester tester, Widget page) => pumpRouted(
        tester,
        initial: '/',
        routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: page)), stubRoute('/owner/firms/:id')],
        overrides: [ownerConsoleRepositoryProvider.overrideWithValue(repo)],
      );

  testWidgets('lists every firm and filters by status', (tester) async {
    await pumpPage(tester, const OwnerFirmsPage());
    for (final id in ['f1', 'f2', 'f3']) {
      expect(find.byKey(Key('owner.firm.$id')), findsOneWidget);
    }

    await tester.tap(find.byKey(const Key('owner.filter.free_forever')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('owner.firm.f2')), findsOneWidget);
    expect(find.byKey(const Key('owner.firm.f1')), findsNothing);
    expect(find.byKey(const Key('owner.firm.f3')), findsNothing);
  });

  testWidgets('wide table shows a Projects column with active projects', (tester) async {
    await pumpRouted(
      tester,
      initial: '/',
      size: const Size(1600, 1000),
      routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold(body: OwnerFirmsPage())), stubRoute('/owner/firms/:id')],
      overrides: [ownerConsoleRepositoryProvider.overrideWithValue(repo)],
    );
    expect(find.text('Projects'), findsOneWidget);
    expect(find.byKey(const Key('owner.projects.f1')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('owner.projects.f1'))).data, '2');
  });

  testWidgets('search narrows the list by name', (tester) async {
    await pumpPage(tester, const OwnerFirmsPage());
    await tester.enterText(find.byKey(const Key('owner.search')), 'kapoor');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('owner.firm.f3')), findsOneWidget);
    expect(find.byKey(const Key('owner.firm.f1')), findsNothing);
  });

  testWidgets('extend trial by 14 days', (tester) async {
    await pumpPage(tester, const OwnerFirmDetailPage(firmId: 'f1'));
    await tester.tap(find.byKey(const Key('owner.extend.14')));
    await tester.pumpAndSettle();
    expect(repo.calls['extendTrial']!.single, ['f1', 14]);
  });

  testWidgets('no extend-trial buttons for free-forever or active firms', (tester) async {
    await pumpPage(tester, const OwnerFirmDetailPage(firmId: 'f2'));
    expect(find.byKey(const Key('owner.extend.14')), findsNothing);
    await pumpPage(tester, const OwnerFirmDetailPage(firmId: 'f3'));
    expect(find.byKey(const Key('owner.extend.14')), findsNothing);
  });

  testWidgets('suspending asks first; cancelling changes nothing', (tester) async {
    await pumpPage(tester, const OwnerFirmDetailPage(firmId: 'f1'));
    await tester.ensureVisible(find.byKey(const Key('owner.status.suspended')));
    await tester.tap(find.byKey(const Key('owner.status.suspended')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.byKey(const Key('owner.cancel')));
    await tester.pumpAndSettle();
    expect(repo.calls['setStatus'], isNull);

    await tester.tap(find.byKey(const Key('owner.status.suspended')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('owner.confirm')));
    await tester.pumpAndSettle();
    expect(repo.calls['setStatus']!.single, ['f1', FirmStatus.suspended]);
  });

  testWidgets('an invalid seller GSTIN blocks saving settings', (tester) async {
    await pumpPage(tester, const PlatformSettingsPage());
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const Key('settings.save')));

    await tester.enterText(find.byKey(const Key('settings.gstin')), '07AAACH7409R1ZZ');
    await tester.pump();
    expect(save().onPressed, isNull);

    await tester.enterText(find.byKey(const Key('settings.gstin')), '27AAPFU0939F1ZV');
    await tester.pump();
    expect(save().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('settings.save')));
    await tester.pumpAndSettle();
    expect(repo.calls['setSetting'], contains(equals(['seller_gstin', '27AAPFU0939F1ZV'])));
  });
}
