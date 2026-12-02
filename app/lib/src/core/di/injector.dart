import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/auth/data/auth_repository_impl.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/presentation/login/login_cubit.dart';
import '../../features/auth/presentation/register/register_cubit.dart';
import '../../features/auth/presentation/session/session_cubit.dart';
import '../../features/bookings/data/bookings_cache.dart';
import '../../features/bookings/data/bookings_repository_impl.dart';
import '../../features/bookings/domain/repositories/bookings_repository.dart';
import '../../features/bookings/presentation/list/bookings_cubit.dart';
import '../../features/nearby/presentation/nearby_cubit.dart';
import '../../features/services/data/services_cache.dart';
import '../../features/services/data/services_repository_impl.dart';
import '../../features/services/domain/repositories/services_repository.dart';
import '../../features/services/presentation/list/services_cubit.dart';
import '../connectivity/connectivity_cubit.dart';
import '../env/app_env.dart';
import '../location/location_service.dart';
import '../logging/app_logger.dart';
import '../network/auth_interceptor.dart';
import '../network/connectivity_interceptor.dart';
import '../network/dio_client.dart';
import '../network/logging_interceptor.dart';
import '../platform/pigeon/keychain_api.g.dart';
import '../push/push_service.dart';
import '../realtime/realtime_socket.dart';
import '../router/app_router.dart';
import '../storage/keychain_token_store.dart';
import '../storage/token_store.dart';

/// Service locator. Used ONLY at the composition root (here, `main`, and
/// where routes build their cubits). Classes receive dependencies through
/// their constructors, so tests pass fakes directly without touching get_it.
final GetIt getIt = GetIt.instance;

/// Registers every dependency. Async because later steps open Hive boxes and
/// read the Keychain before the first frame.
///
/// - `registerSingleton`: created now (cheap, needed immediately).
/// - `registerLazySingleton`: created on first use, then reused.
/// - `registerFactory` (later, for cubits): a fresh instance each time, so
///   screen state never leaks between visits.
Future<void> configureDependencies(AppEnv env) async {
  // Local cache (Hive). Opened BEFORE the first frame so screens can show
  // cached data instantly. Stored under Library/Caches: re-downloadable
  // data, not backed up to iCloud (Apple's storage guidelines); if iOS
  // purges it, we simply refetch.
  final cacheDir = await getApplicationCacheDirectory();
  Hive.init(cacheDir.path);
  final servicesBox = await Hive.openBox<String>(ServicesCache.boxName);
  final bookingsBox = await Hive.openBox<String>(BookingsCache.boxName);

  getIt
    ..registerSingleton<AppEnv>(env)
    ..registerSingleton<ServicesCache>(ServicesCache(servicesBox))
    ..registerSingleton<BookingsCache>(BookingsCache(bookingsBox))
    ..registerSingleton<AppLogger>(AppLogger())
    ..registerLazySingleton<AppRouter>(() => AppRouter(session: getIt()))
    // Native modules (Pigeon-generated Dart side).
    ..registerLazySingleton<KeychainHostApi>(KeychainHostApi.new)
    // User location via our Swift Core Location module.
    ..registerLazySingleton<LocationService>(NativeLocationService.new)
    // Tokens live in the iOS Keychain via our Swift module.
    ..registerLazySingleton<TokenStore>(() => KeychainTokenStore(getIt()))
    // Online/offline state. Its ping uses its own bare Dio (no interceptors,
    // short timeout) so probing can't feed back into the interceptor below.
    ..registerLazySingleton<ConnectivityCubit>(() {
      final pingDio = buildDio(env)
        ..options.connectTimeout = const Duration(seconds: 3);
      return ConnectivityCubit(
        connectivity: Connectivity(),
        pingServer: () async {
          try {
            await pingDio.get<void>('/health');
            return true;
          } on DioException {
            return false;
          }
        },
      );
    })
    ..registerLazySingleton<ConnectivityInterceptor>(
      () => ConnectivityInterceptor(getIt()),
    )
    ..registerLazySingleton<LoggingInterceptor>(
      () => LoggingInterceptor(getIt()),
    )
    ..registerLazySingleton<AuthInterceptor>(
      () => AuthInterceptor(
        tokenStore: getIt(),
        // No auth interceptor on this one: used for refresh + retry.
        plainDio: buildDio(
          env,
          interceptors: [
            getIt<ConnectivityInterceptor>(),
            getIt<LoggingInterceptor>(),
          ],
        ),
        logger: getIt(),
      ),
    )
    // The app's main HTTP client. Order matters: connectivity + logging
    // observe first (they see every 401), then auth handles it.
    ..registerLazySingleton<Dio>(
      () => buildDio(
        env,
        interceptors: [
          getIt<ConnectivityInterceptor>(),
          getIt<LoggingInterceptor>(),
          getIt<AuthInterceptor>(),
        ],
      ),
    )
    // Live booking updates. The handshake needs a valid access token; after
    // a failed attempt (maybe a 401 from an expired token) one cheap REST
    // call goes through AuthInterceptor first, which refreshes the token.
    ..registerLazySingleton<RealtimeSocket>(
      () => RealtimeSocket(
        url: env.wsUrl,
        logger: getIt(),
        accessToken: ({required afterFailure}) async {
          if (afterFailure) {
            try {
              await getIt<Dio>().get<void>(
                '/bookings/me',
                queryParameters: {'size': 1},
              );
            } on DioException {
              // Offline or server down: the retry backoff handles it.
            }
          }
          return (await getIt<TokenStore>().read())?.accessToken;
        },
      ),
      dispose: (socket) => socket.dispose(),
    )
    // Push: token → POST /devices (auth via the main Dio); a tapped
    // notification's `link` opens like a deep link.
    ..registerLazySingleton<PushService>(
      () => PushService(
        registerToken: (token) => getIt<Dio>().post<void>(
          '/devices',
          data: {'token': token, 'platform': 'ios'},
        ),
        openLink: (link) {
          final uri = Uri.tryParse(link);
          if (uri == null) return;
          getIt<AppRouter>().router.go(
            AppRouter.appPathFromDeepLink(uri) ?? link,
          );
        },
        logger: getIt(),
      ),
      dispose: (push) => push.dispose(),
    )
    // Features
    ..registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        dio: getIt(),
        tokenStore: getIt(),
        keychain: getIt(),
        logger: getIt(),
        sessionExpired: getIt<AuthInterceptor>().sessionExpired,
        caches: [getIt<ServicesCache>(), getIt<BookingsCache>()],
      ),
    )
    ..registerLazySingleton<ServicesRepository>(
      () =>
          ServicesRepositoryImpl(dio: getIt(), cache: getIt(), logger: getIt()),
    )
    ..registerLazySingleton<BookingsRepository>(
      () => BookingsRepositoryImpl(
        dio: getIt(),
        cache: getIt(),
        logger: getIt(),
        socket: getIt(),
      ),
    )
    // App-wide state (one instance, provided at the root; the router reads
    // it too). Screen cubits will use registerFactory instead.
    ..registerLazySingleton<SessionCubit>(
      () => SessionCubit(
        getIt(),
        minimumSplash: const Duration(milliseconds: 1500),
      ),
    )
    // Screen cubits: a fresh instance per visit (no stale form state).
    ..registerFactory<LoginCubit>(() => LoginCubit(getIt()))
    ..registerFactory<RegisterCubit>(() => RegisterCubit(getIt()))
    ..registerFactory<ServicesCubit>(
      () => ServicesCubit(
        repository: getIt(),
        location: getIt(),
        connectivity: getIt(),
      ),
    )
    ..registerFactory<NearbyCubit>(
      () => NearbyCubit(location: getIt(), services: getIt()),
    )
    // One per "My bookings" tab: the tab is passed in at creation,
    // getIt<BookingsCubit>(param1: BookingsTab.upcoming).
    ..registerFactoryParam<BookingsCubit, BookingsTab, void>(
      (tab, _) =>
          BookingsCubit(repository: getIt(), tab: tab, connectivity: getIt()),
    );
}
