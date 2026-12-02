import 'dart:async';
import 'dart:ui';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/core/connectivity/connectivity_cubit.dart';
import 'src/core/di/injector.dart';
import 'src/core/env/app_env.dart';
import 'src/core/logging/app_bloc_observer.dart';
import 'src/core/logging/app_logger.dart';
import 'src/core/push/push_service.dart';
import 'src/core/realtime/realtime_lifecycle.dart';
import 'src/core/router/app_router.dart';
import 'src/features/auth/presentation/session/session_cubit.dart';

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
  Bloc.observer = AppBlocObserver(logger);
  logger.info('Starting ServeEasy (env: ${env.name})');

  // Check the Keychain for a saved session while the splash is showing; the
  // router redirects as soon as the result is emitted.
  unawaited(getIt<SessionCubit>().restore());
  // Start watching the network path (and probing the server when offline).
  unawaited(getIt<ConnectivityCubit>().start());
  // Live booking updates: socket open while signed in and in the foreground.
  final session = getIt<SessionCubit>();
  // Registered so it has an owner and is disposed with the container.
  getIt.registerSingleton(
    RealtimeLifecycle(
      socket: getIt(),
      initiallySignedIn: session.state is SessionAuthenticated,
      signedIn: session.stream.map((state) => state is SessionAuthenticated),
      online: getIt<ConnectivityCubit>().stream,
    ),
    dispose: (lifecycle) => lifecycle.dispose(),
  );

  runApp(
    ServeEasyApp(
      router: getIt<AppRouter>().router,
      session: getIt<SessionCubit>(),
      connectivity: getIt<ConnectivityCubit>(),
    ),
  );

  // Push AFTER runApp: a tap that cold-started the app is delivered as
  // soon as Dart is listening, and it navigates the router — which must
  // already be running. (Signed out? The redirect keeps it in `?from=`.)
  unawaited(
    getIt<PushService>().start(
      initiallySignedIn: session.state is SessionAuthenticated,
      signedIn: session.stream.map((state) => state is SessionAuthenticated),
    ),
  );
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
