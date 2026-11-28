import 'package:material_ui/material_ui.dart';

class NavDestination {
  const NavDestination({required this.icon, required this.label, this.selectedIcon});

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
}

/// Phone (< 600): bottom bar. Tablet (600–1023): rail. Desktop (≥ 1024): extended rail.
class AdaptiveScaffold extends StatelessWidget {
  const AdaptiveScaffold({
    super.key,
    required this.title,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.body,
    this.actions = const [],
    this.railHeader,
  });

  static const compactMax = 600.0;
  static const extendedMin = 1024.0;

  final Widget title;
  final List<NavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget body;
  final List<Widget> actions;

  /// Shown at the top of the rail on wide screens (e.g. the firm switcher).
  final Widget? railHeader;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final appBar = AppBar(title: title, actions: actions);

    if (width < compactMax || destinations.length < 2) {
      return Scaffold(
        appBar: appBar,
        body: SafeArea(child: body),
        bottomNavigationBar: destinations.length < 2
            ? null
            : NavigationBar(
                selectedIndex: selectedIndex,
                onDestinationSelected: onSelect,
                destinations: [
                  for (final d in destinations)
                    NavigationDestination(
                        icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon ?? d.icon), label: d.label),
                ],
              ),
      );
    }

    final extended = width >= extendedMin;
    return Scaffold(
      appBar: appBar,
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              extended: extended,
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelect,
              labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
              leading: railHeader,
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                      icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon ?? d.icon), label: Text(d.label)),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
