import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_spacing.dart';

/// Shown at launch while the saved session is read from the Keychain.
///
/// It has no logic of its own: bootstrap starts `SessionCubit.restore()`,
/// and the router's redirect leaves this page as soon as the session state
/// is known (usually within a few milliseconds).
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: colors.primary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.m,
          children: [
            // Decorative: the app name below already says what this is.
            ExcludeSemantics(
              child: Icon(
                Icons.home_repair_service,
                size: 72,
                color: colors.onPrimary,
              ),
            ),
            Text(
              'ServeEasy',
              style: text.headlineMedium?.copyWith(color: colors.onPrimary),
            ),
            SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.onPrimary,
                semanticsLabel: 'Loading',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
