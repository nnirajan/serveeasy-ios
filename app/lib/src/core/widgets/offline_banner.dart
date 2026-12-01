import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../connectivity/connectivity_cubit.dart';
import '../theme/app_spacing.dart';

/// Thin strip shown while offline (brief: "show cached data with an offline
/// banner"). Collapses to nothing when online; slides in/out with animation.
///
/// Placed once in the app shell, so every signed-in screen gets it.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    // Rebuild only when online/offline flips.
    final online = context.select((ConnectivityCubit cubit) => cubit.state);
    final colors = Theme.of(context).colorScheme;

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      child: online
          // Zero height when online (full width keeps AnimatedSize smooth).
          ? const SizedBox(width: double.infinity)
          : Semantics(
              // VoiceOver announces it when it appears.
              liveRegion: true,
              container: true,
              child: ColoredBox(
                // Inverse surface: high contrast in light and dark mode.
                color: colors.inverseSurface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.m,
                    vertical: AppSpacing.s,
                  ),
                  child: Row(
                    spacing: AppSpacing.s,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.cloud_off,
                          size: 18,
                          color: colors.onInverseSurface,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          "You're offline. Showing saved data.",
                          style: TextStyle(color: colors.onInverseSurface),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
