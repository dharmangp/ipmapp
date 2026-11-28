import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/layout/adaptive_scaffold.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpAt(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: AdaptiveScaffold(
        title: const Text('IPMAPP'),
        destinations: const [
          NavDestination(icon: Icons.home_outlined, label: 'Home'),
          NavDestination(icon: Icons.group_outlined, label: 'Team'),
        ],
        selectedIndex: 0,
        onSelect: (_) {},
        body: const Text('body'),
      ),
    ));
  }

  testWidgets('phone width uses a bottom navigation bar', (tester) async {
    await pumpAt(tester, 400);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('tablet width uses a compact rail', (tester) async {
    await pumpAt(tester, 800);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).extended, isFalse);
  });

  testWidgets('desktop width uses an extended rail', (tester) async {
    await pumpAt(tester, 1200);
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).extended, isTrue);
  });
}
