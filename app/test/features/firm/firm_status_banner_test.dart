import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/features/firm/models/firm_status_summary.dart';
import 'package:ipmapp/features/firm/ui/firm_status_banner.dart';
import 'package:ipmapp/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final now = DateTime(2026, 12, 1, 10);

  FirmStatusSummary summary(FirmStatus status, WriteMode mode, {DateTime? trialEnds, DateTime? graceEnds}) =>
      FirmStatusSummary(
        status: status,
        writeMode: mode,
        planId: 'starter',
        trialEndsAt: trialEnds ?? now.add(const Duration(days: 14)),
        graceEndsAt: graceEnds,
        coreUsers: 1,
        coreUserLimit: 3,
      );

  Future<void> pump(WidgetTester tester, FirmStatusSummary s) => tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: FirmStatusBanner(summary: s, now: now)),
      ));

  testWidgets('trial shows days left', (tester) async {
    await pump(tester, summary(FirmStatus.trial, WriteMode.full, trialEnds: now.add(const Duration(days: 5))));
    expect(find.textContaining('5 days left'), findsOneWidget);
  });

  testWidgets('free-forever shows no banner', (tester) async {
    await pump(tester, summary(FirmStatus.freeForever, WriteMode.full));
    expect(find.byType(MaterialBanner), findsNothing);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('active shows no banner', (tester) async {
    await pump(tester, summary(FirmStatus.active, WriteMode.full));
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('grace period shows the date site staff can work until', (tester) async {
    await pump(
        tester,
        summary(FirmStatus.trial, WriteMode.freeRolesOnly,
            trialEnds: now.subtract(const Duration(days: 1)), graceEnds: DateTime(2027, 1, 10)));
    expect(find.textContaining('10 Jan 2027'), findsOneWidget);
  });

  testWidgets('read-only and suspended have their own messages', (tester) async {
    await pump(tester, summary(FirmStatus.pastDue, WriteMode.none));
    expect(find.text('Read-only: renew your plan to continue.'), findsOneWidget);
    await pump(tester, summary(FirmStatus.suspended, WriteMode.none));
    expect(find.text('Account suspended: contact support.'), findsOneWidget);
  });
}
