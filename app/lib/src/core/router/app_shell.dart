import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';
import '../widgets/offline_banner.dart';

/// Bottom-level navigation for the signed-in app.
///
/// iPhone: bottom [NavigationBar]. Wide (iPad, or phone landscape >= 700pt):
/// side [NavigationRail], which leaves room for list-detail layouts.
///
/// [navigationShell] is go_router's `StatefulNavigationShell`: each tab is its
/// own Navigator kept alive in an IndexedStack, so switching tabs preserves
/// scroll position and pushed detail pages.
class AppShell extends StatelessWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const _destinations = [
    (
      icon: Icons.home_repair_service_outlined,
      active: Icons.home_repair_service,
      label: 'Services',
    ),
    (icon: Icons.map_outlined, active: Icons.map, label: 'Nearby'),
    (
      icon: Icons.event_note_outlined,
      active: Icons.event_note,
      label: 'Bookings',
    ),
    (icon: Icons.person_outline, active: Icons.person, label: 'Profile'),
  ];

  void _onSelect(int index) => navigationShell.goBranch(
    index,
    // Tapping the active tab again pops it back to its root, like UIKit tabs.
    initialLocation: index == navigationShell.currentIndex,
  );

  @override
  Widget build(BuildContext context) {
    final isWide = Breakpoints.isWide(MediaQuery.sizeOf(context).width);

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              child: NavigationRail(
                selectedIndex: navigationShell.currentIndex,
                onDestinationSelected: _onSelect,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final d in _destinations)
                    NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.active),
                      label: Text(d.label),
                    ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            // iPad: banner at the bottom of the content area.
            Expanded(
              child: Column(
                children: [
                  Expanded(child: navigationShell),
                  const OfflineBanner(),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      // iPhone: banner just above the tab bar.
      body: Column(
        children: [
          Expanded(child: navigationShell),
          const OfflineBanner(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _onSelect,
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.active),
              label: d.label,
            ),
        ],
      ),
    );
  }
}
