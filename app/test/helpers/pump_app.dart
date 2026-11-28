import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ipmapp/core/theme/app_theme.dart';
import 'package:ipmapp/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Pumps [routes] inside the real theme and localizations, starting at [initial].
/// Every other path a page navigates to should be in [routes] (use [stubRoute]).
Future<GoRouter> pumpRouted(
  WidgetTester tester, {
  required String initial,
  required List<RouteBase> routes,
  List<Override> overrides = const [],
  Size size = const Size(800, 1200),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(initialLocation: initial, routes: routes);
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
    child: MaterialApp.router(
      theme: buildLightTheme(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  ));
  await tester.pumpAndSettle();
  return router;
}

/// A placeholder page that only shows its path, for asserting navigation.
GoRoute stubRoute(String path) =>
    GoRoute(path: path, builder: (_, state) => Scaffold(body: Text('route:${state.uri}')));
