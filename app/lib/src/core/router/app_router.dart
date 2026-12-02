import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/login/login_cubit.dart';
import '../../features/auth/presentation/login/login_page.dart';
import '../../features/auth/presentation/register/register_cubit.dart';
import '../../features/auth/presentation/register/register_page.dart';
import '../../features/auth/presentation/session/session_cubit.dart';
import '../../features/auth/presentation/splash/splash_page.dart';
import '../../features/bookings/domain/entities/booking.dart';
import '../../features/bookings/domain/repositories/bookings_repository.dart'
    show BookingsTab;
import '../../features/bookings/presentation/create/create_booking_cubit.dart';
import '../../features/bookings/presentation/create/create_booking_page.dart';
import '../../features/bookings/presentation/detail/booking_detail_cubit.dart';
import '../../features/bookings/presentation/detail/booking_detail_page.dart';
import '../../features/bookings/presentation/list/bookings_page.dart';
import '../../features/nearby/presentation/nearby_cubit.dart';
import '../../features/nearby/presentation/nearby_page.dart';
import '../../features/profile/presentation/profile_page.dart';
import '../../features/services/domain/entities/service.dart';
import '../../features/services/presentation/detail/service_detail_cubit.dart';
import '../../features/services/presentation/detail/service_detail_page.dart';
import '../../features/services/presentation/list/services_cubit.dart';
import '../../features/services/presentation/list/services_page.dart';
import '../di/injector.dart';
import '../push/push_service.dart';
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
      navigatorKey: _rootNavigatorKey,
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
    // Custom-scheme deep link → app path first; the next pass applies the
    // session rules below to it like any other page.
    if (appPathFromDeepLink(state.uri) case final path?) return path;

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

  /// First booking → the moment to ask for notifications ("we'll tell you
  /// when it's confirmed"). Only prompts if never asked; a denial gets one
  /// calm explanation, not a nag (iOS won't show the prompt again anyway).
  static Future<void> _askForPushPermission() async {
    final access = await getIt<PushService>().askIfNeeded();
    if (access != PushAccess.denied) return;
    scaffoldMessengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text(
          "Notifications are off. You'll still see status changes in "
          'My bookings.',
        ),
      ),
    );
  }

  /// `serveeasy://bookings/42` → `/bookings/42`.
  ///
  /// In a custom-scheme URL the first segment is the URI *host*
  /// (`bookings`), and go_router matches only the path (`/42`), so it
  /// would show "not found". Moving the host back into the path makes the
  /// link map 1:1 onto our routes. Public (and static) for unit tests.
  static String? appPathFromDeepLink(Uri uri) {
    if (uri.scheme != deepLinkScheme || uri.host.isEmpty) return null;
    return Uri(
      path: '/${uri.host}${uri.path}',
      query: uri.hasQuery ? uri.query : null,
    ).toString();
  }

  /// Registered in Info.plist (`CFBundleURLSchemes`).
  static const deepLinkScheme = 'serveeasy';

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

  /// The top-level Navigator, ABOVE the tab shell. Detail routes use it as
  /// their `parentNavigatorKey`, so they're pushed over the tab bar (like
  /// UIKit's `hidesBottomBarWhenPushed`) instead of inside the tab.
  static final _rootNavigatorKey = GlobalKey<NavigatorState>();

  /// Given to MaterialApp: shows app-level snackbars that must survive the
  /// navigation that just happened (e.g. after booking).
  static final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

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
              // `..load()`: start loading as soon as the cubit is created.
              builder: (context, state) => BlocProvider(
                create: (_) => getIt<ServicesCubit>()..load(),
                child: const ServicesPage(),
              ),
              routes: [
                GoRoute(
                  path: ':id',
                  // Full screen over the tab bar (see _rootNavigatorKey).
                  parentNavigatorKey: _rootNavigatorKey,
                  builder: (context, state) => BlocProvider(
                    create: (_) => ServiceDetailCubit(
                      repository: getIt(),
                      serviceId: state.pathParameters['id']!,
                      // From the list: shown instantly. Deep link: null.
                      initial: state.extra is Service
                          ? state.extra! as Service
                          : null,
                    )..load(),
                    child: const ServiceDetailPage(),
                  ),
                  routes: [
                    GoRoute(
                      // /services/:id/book — over the tab bar, like detail.
                      path: 'book',
                      parentNavigatorKey: _rootNavigatorKey,
                      // Needs the Service from the detail screen (`extra`).
                      // Without it (deep link / restored URL) → the detail.
                      redirect: (context, state) => state.extra is Service
                          ? null
                          : Routes.serviceDetail(state.pathParameters['id']!),
                      builder: (context, state) {
                        final service = state.extra! as Service;
                        return BlocProvider(
                          create: (_) => CreateBookingCubit(
                            repository: getIt(),
                            serviceId: service.id,
                          )..loadSlots(),
                          child: CreateBookingPage(
                            service: service,
                            onBooked: _askForPushPermission,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.nearby,
              // `..start()`: check access / ask, then load providers.
              builder: (context, state) => BlocProvider(
                create: (_) => getIt<NearbyCubit>()..start(),
                child: const NearbyPage(),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.bookings,
              // `?tab=` selects the tab; missing/unknown → Upcoming.
              builder: (context, state) => BookingsPage(
                tab:
                    BookingsTab.values
                        .asNameMap()[state.uri.queryParameters['tab']] ??
                    BookingsTab.upcoming,
              ),
              routes: [
                GoRoute(
                  path: ':id',
                  // Full screen over the tab bar (see _rootNavigatorKey).
                  parentNavigatorKey: _rootNavigatorKey,
                  builder: (context, state) => BlocProvider(
                    create: (_) => BookingDetailCubit(
                      repository: getIt(),
                      bookingId: state.pathParameters['id']!,
                      // From the list / create flow: shown instantly.
                      // Deep link or push tap: null → loads.
                      initial: state.extra is Booking
                          ? state.extra! as Booking
                          : null,
                    )..load(),
                    child: const BookingDetailPage(),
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
