import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/app.dart';
import 'package:ipmapp/core/router/app_router.dart';
import 'package:ipmapp/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('app boots and shows title from l10n', (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (context, _) => Text(AppLocalizations.of(context).appTitle)),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [appRouterProvider.overrideWithValue(router)],
      child: const IpmApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('IPMAPP'), findsOneWidget);
  });
}
