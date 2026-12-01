import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../../features/auth/data/auth_repository_impl.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/presentation/login/login_cubit.dart';
import '../../features/auth/presentation/register/register_cubit.dart';
import '../../features/auth/presentation/session/session_cubit.dart';
import '../env/app_env.dart';
import '../logging/app_logger.dart';
import '../network/auth_interceptor.dart';
import '../network/dio_client.dart';
import '../network/logging_interceptor.dart';
import '../platform/pigeon/keychain_api.g.dart';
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
  getIt
    ..registerSingleton<AppEnv>(env)
    ..registerSingleton<AppLogger>(AppLogger())
    ..registerLazySingleton<AppRouter>(() => AppRouter(session: getIt()))
    // Native modules (Pigeon-generated Dart side).
    ..registerLazySingleton<KeychainHostApi>(KeychainHostApi.new)
    // Tokens live in the iOS Keychain via our Swift module.
    ..registerLazySingleton<TokenStore>(() => KeychainTokenStore(getIt()))
    ..registerLazySingleton<LoggingInterceptor>(
      () => LoggingInterceptor(getIt()),
    )
    ..registerLazySingleton<AuthInterceptor>(
      () => AuthInterceptor(
        tokenStore: getIt(),
        // No auth interceptor on this one: used for refresh + retry.
        plainDio: buildDio(env, interceptors: [getIt<LoggingInterceptor>()]),
        logger: getIt(),
      ),
    )
    // The app's main HTTP client. Order matters: logging first (see
    // LoggingInterceptor), then auth.
    ..registerLazySingleton<Dio>(
      () => buildDio(
        env,
        interceptors: [getIt<LoggingInterceptor>(), getIt<AuthInterceptor>()],
      ),
    )
    // Features
    ..registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        dio: getIt(),
        tokenStore: getIt(),
        keychain: getIt(),
        logger: getIt(),
        sessionExpired: getIt<AuthInterceptor>().sessionExpired,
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
    ..registerFactory<RegisterCubit>(() => RegisterCubit(getIt()));
}
