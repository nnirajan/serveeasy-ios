import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/core/di/injector.dart';
import 'src/core/env/app_env.dart';
import 'src/core/logging/app_logger.dart';
import 'src/core/router/app_router.dart';

/// Everything that must happen before the first frame, in one place.
///
/// `main.dart` only decides WHICH config to use; this decides HOW the app
/// starts. If flavors are added later (`main_dev.dart`, `main_prod.dart`),
/// each entry point is a one-liner calling this.
Future<void> bootstrap(AppEnv env) async {
  // Must run before any platform channel call (Keychain, Hive path) that
  // happens before runApp.
  WidgetsFlutterBinding.ensureInitialized();

  await configureDependencies(env);

  final logger = getIt<AppLogger>();
  _installErrorHandlers(logger);
  logger.info('Starting ServeEasy (env: ${env.name})');

  runApp(ServeEasyApp(router: getIt<AppRouter>().router));
}

/// Routes every uncaught error through the redacting logger.
/// (A crash reporter like Crashlytics would be called here too.)
void _installErrorHandlers(AppLogger logger) {
  // Errors thrown while building, laying out or painting widgets.
  FlutterError.onError = (details) {
    logger.error(
      'Flutter framework error',
      error: details.exception,
      stackTrace: details.stack,
    );
    // Keep the default red error screen / console dump in debug.
    FlutterError.presentError(details);
  };

  // Uncaught async errors (un-awaited futures, platform-channel callbacks).
  // Returning true = "handled", so the engine doesn't also report it.
  // This replaces the older `runZonedGuarded` wrapper.
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    logger.error('Uncaught error', error: error, stackTrace: stackTrace);
    return true;
  };
}
