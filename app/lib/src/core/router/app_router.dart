import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/login/login_cubit.dart';
import '../../features/auth/presentation/login/login_page.dart';
import '../../features/auth/presentation/register/register_cubit.dart';
import '../../features/auth/presentation/register/register_page.dart';
import '../../features/auth/presentation/session/session_cubit.dart';
import '../../features/auth/presentation/splash/splash_page.dart';
import '../../features/profile/presentation/profile_page.dart';
import '../di/injector.dart';
import 'app_shell.dart';
import 'placeholder_page.dart';
import 'routes.dart';

/// Owns the app's single [GoRouter].
///
/// Created once (singleton in DI) — recreating a GoRouter on rebuild would
/// reset navigation state.
///
/// Acts as the app coordinator: [_redirect] decides which flow is allowed
/// for the current [SessionState], and re-runs whenever the session changes.
class AppRouter {
  AppRouter({required SessionCubit session})
    : _session = session,
      _sessionChanges = _StreamListenable(session.stream) {
    router = GoRouter(
      initialLocation: Routes.splash,
      routes: _routes,
      redirect: _redirect,
      refreshListenable: _sessionChanges,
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
  }

  final SessionCubit _session;
  final _StreamListenable _sessionChanges;
  late final GoRouter router;

  static const _authPages = {Routes.login, Routes.register};

  /// Runs before every navigation (and on every session change).
  /// Returns where to go instead, or null to allow the requested page.
  ///
  /// The originally requested page is kept in `?from=` so that a deep link
  /// opened while signed out (or during splash) still lands after login.
  String? _redirect(BuildContext context, GoRouterState state) {
    final location = state.matchedLocation;
    final onAuthPage = _authPages.contains(location);
    final onSplash = location == Routes.splash;
    // Where the user really wanted to go (only in-app paths are accepted).
    final from = state.uri.queryParameters['from'] ?? state.uri.toString();
    final target = from.startsWith('/') && from != Routes.splash ? from : null;

    switch (_session.state) {
      case SessionUnknown():
        // Still reading the Keychain: hold on splash.
        return onSplash ? null : _withFrom(Routes.splash, target);
      case SessionUnauthenticated(:final reason):
        if (onAuthPage) return null;
        // Remember the requested page only for someone who was never signed
        // in (cold start / deep link). After a logout or an expired session,
        // the next login starts fresh on the Services tab.
        final keepFrom = reason == SignedOutReason.notSignedIn;
        final from = onSplash ? _fromParam(state) : target;
        return _withFrom(Routes.login, keepFrom ? from : null);
      case SessionAuthenticated():
        // Signed in: leave splash/login/register for the requested page.
        if (onSplash || onAuthPage) return _fromParam(state) ?? Routes.services;
        return null;
    }
  }

  static String? _fromParam(GoRouterState state) {
    final from = state.uri.queryParameters['from'];
    return from != null && from.startsWith('/') ? from : null;
  }

  static String _withFrom(String path, String? from) => from == null
      ? path
      : Uri(path: path, queryParameters: {'from': from}).toString();

  void dispose() {
    _sessionChanges.dispose();
    router.dispose();
  }

  static final List<RouteBase> _routes = [
    GoRoute(
      path: Routes.splash,
      builder: (context, state) => const SplashPage(),
    ),
    GoRoute(
      path: Routes.login,
      // The route owns the screen's cubit: created on entry, closed on exit.
      builder: (context, state) => BlocProvider(
        create: (_) => getIt<LoginCubit>(),
        child: const LoginPage(),
      ),
      routes: [
        // Child of login → /login/register is stacked ON TOP of login.
        GoRoute(
          path: 'register', // relative to the parent: /login + /register
          builder: (context, state) => BlocProvider(
            create: (_) => getIt<RegisterCubit>(),
            child: const RegisterPage(),
          ),
        ),
      ],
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
              builder: (context, state) => const ProfilePage(),
            ),
          ],
        ),
      ],
    ),
  ];
}

/// Adapts a Stream (the cubit's state changes) to the [Listenable] that
/// go_router's `refreshListenable` expects: every event → notifyListeners()
/// → go_router re-runs `redirect`.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<Object?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _subscription;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
