import 'package:go_router/go_router.dart';

import 'app_shell.dart';
import 'placeholder_page.dart';
import 'routes.dart';

/// Owns the app's single [GoRouter].
///
/// Created once (singleton in DI) — recreating a GoRouter on rebuild would
/// reset navigation state. Step 6 adds `redirect` + `refreshListenable`
/// driven by the session state (splash → login vs. services).
class AppRouter {
  AppRouter({String initialLocation = Routes.services})
    : router = GoRouter(
        initialLocation: initialLocation,
        routes: _routes,
        // Unknown paths, e.g. a malformed deep link, land here, not on a crash.
        errorBuilder: (context, state) => PlaceholderPage(
          title: 'Page not found',
          actions: [
            (
              label: 'Go to services',
              onPressed: () => context.go(Routes.services),
            ),
          ],
        ),
      );

  final GoRouter router;

  static final List<RouteBase> _routes = [
    GoRoute(
      path: Routes.splash,
      builder: (context, state) => const PlaceholderPage(title: 'Splash'),
    ),
    GoRoute(
      path: Routes.login,
      builder: (context, state) => const PlaceholderPage(title: 'Login'),
    ),
    GoRoute(
      path: Routes.register,
      builder: (context, state) => const PlaceholderPage(title: 'Register'),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(navigationShell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.services,
              builder: (context, state) => PlaceholderPage(
                title: 'Services',
                actions: [
                  (
                    label: 'Open service 1',
                    onPressed: () => context.go(Routes.serviceDetail('1')),
                  ),
                ],
              ),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (context, state) => PlaceholderPage(
                    title: 'Service ${state.pathParameters['id']}',
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.nearby,
              builder: (context, state) =>
                  const PlaceholderPage(title: 'Nearby'),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.bookings,
              builder: (context, state) =>
                  const PlaceholderPage(title: 'My bookings'),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (context, state) => PlaceholderPage(
                    title: 'Booking ${state.pathParameters['id']}',
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.profile,
              builder: (context, state) =>
                  const PlaceholderPage(title: 'Profile'),
            ),
          ],
        ),
      ],
    ),
  ];
}
