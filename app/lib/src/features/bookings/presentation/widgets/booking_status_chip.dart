import 'package:material_ui/material_ui.dart';

import '../../domain/entities/booking_status.dart';

/// Coloured status label, used by the list cards and the detail screen.
///
/// Always text + colour, never colour alone (colour-blind users, VoiceOver).
/// Colours come from the theme's colour scheme, so both themes keep contrast.
class BookingStatusChip extends StatelessWidget {
  const BookingStatusChip(this.status, {super.key});

  final BookingStatus status;

  static String label(BookingStatus status) => switch (status) {
    BookingStatus.pending => 'Pending',
    BookingStatus.confirmed => 'Confirmed',
    BookingStatus.inProgress => 'In progress',
    BookingStatus.completed => 'Completed',
    BookingStatus.cancelled => 'Cancelled',
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Each container colour is paired with its matching "on" colour.
    final (background, foreground) = switch (status) {
      BookingStatus.pending => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      BookingStatus.confirmed => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      BookingStatus.inProgress => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      BookingStatus.completed => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      BookingStatus.cancelled => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
    };

    return Semantics(
      label: 'Status: ${label(status)}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            label(status),
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: foreground),
          ),
        ),
      ),
    );
  }
}
