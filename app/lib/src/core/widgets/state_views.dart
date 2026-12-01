import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';

// Full-area views for the three non-data states every data screen needs
// (brief: loading, empty, error with retry). Shared so every screen looks and
// behaves the same; each screen only supplies its own text.

/// Centred spinner while there's nothing to show yet.
class LoadingView extends StatelessWidget {
  const LoadingView({this.label = 'Loading', super.key});

  /// Read by VoiceOver (the spinner itself has no text).
  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(child: CircularProgressIndicator(semanticsLabel: label));
  }
}

/// Nothing to show — not an error (e.g. no services match the search).
class EmptyView extends StatelessWidget {
  const EmptyView({
    required this.title,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
    super.key,
  });

  final String title;
  final String? message;
  final IconData icon;

  /// Optional way out, e.g. "Clear filters".
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return _MessageView(
      icon: icon,
      title: title,
      message: message,
      action: action,
    );
  }
}

/// Something failed; always offers Retry (brief requirement).
class ErrorView extends StatelessWidget {
  const ErrorView({
    required this.message,
    required this.onRetry,
    this.title = "Couldn't load this",
    super.key,
  });

  final String title;

  /// Usually `AppFailure.message` — already safe to show.
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _MessageView(
      icon: Icons.error_outline,
      iconColor: Theme.of(context).colorScheme.error,
      title: title,
      message: message,
      action: FilledButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('Retry'),
      ),
    );
  }
}

/// Shared layout: icon, title, message, action — centred, scrollable (large
/// Dynamic Type never overflows), readable width on iPad.
class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.iconColor,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.s,
            children: [
              // Decorative: the title says what happened.
              ExcludeSemantics(
                child: Icon(
                  icon,
                  size: 56,
                  color: iconColor ?? theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (message != null)
                Text(
                  message!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              if (action != null) ...[
                const SizedBox(height: AppSpacing.s),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
