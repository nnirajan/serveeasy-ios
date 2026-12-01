import 'package:get_it/get_it.dart';

import '../env/app_env.dart';
import '../logging/app_logger.dart';
import '../router/app_router.dart';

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
    ..registerLazySingleton<AppRouter>(AppRouter.new);
}
