import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';

/// Root widget. Takes the router as a parameter (not from get_it) so widget
/// tests can pump it with any router.
class ServeEasyApp extends StatelessWidget {
  const ServeEasyApp({required this.router, super.key});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'ServeEasy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      // Follows the iOS appearance setting, including live changes.
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
