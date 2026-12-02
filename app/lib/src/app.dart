import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/connectivity/connectivity_cubit.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/session/session_cubit.dart';

/// Root widget. Takes its dependencies as parameters (not from get_it) so
/// widget tests can pump it with any router / session.
class ServeEasyApp extends StatelessWidget {
  const ServeEasyApp({
    required this.router,
    required this.session,
    required this.connectivity,
    super.key,
  });

  final GoRouter router;
  final SessionCubit session;
  final ConnectivityCubit connectivity;

  @override
  Widget build(BuildContext context) {
    // App-wide state available to every screen via context.read/select.
    // `.value`: the cubit is owned by DI (app lifetime), so the provider must
    // NOT close it when this widget is disposed.
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: session),
        BlocProvider.value(value: connectivity),
      ],
      child: MaterialApp.router(
        title: 'ServeEasy',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        // Follows the iOS appearance setting, including live changes.
        themeMode: ThemeMode.system,
        routerConfig: router,
        scaffoldMessengerKey: AppRouter.scaffoldMessengerKey,
      ),
    );
  }
}
