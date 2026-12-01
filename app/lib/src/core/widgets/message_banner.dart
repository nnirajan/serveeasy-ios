import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';

/// Inline info/error message. Inline (not a snackbar) so it stays visible
/// and VoiceOver reads it in order; `liveRegion` announces it on appearance.
class MessageBanner extends StatelessWidget {
  const MessageBanner(this.message, {this.isError = false, super.key});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Container/on-container pairs from the theme: contrast-safe in light and
    // dark mode.
    final background = isError
        ? colors.errorContainer
        : colors.secondaryContainer;
    final foreground = isError
        ? colors.onErrorContainer
        : colors.onSecondaryContainer;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: background,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        child: Text(message, style: TextStyle(color: foreground)),
      ),
    );
  }
}
