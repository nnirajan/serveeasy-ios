/// Lifecycle of a booking, and the rules for moving between states.
///
/// ```text
///   PENDING ──► CONFIRMED ──► IN_PROGRESS ──► COMPLETED
///      │            │
///      └────────────┴──► CANCELLED
/// ```
///
/// Pure Dart (no Flutter imports): the UI asks these rules what to offer
/// (e.g. whether to show "Cancel"), and the live-update code uses them to
/// ignore impossible status changes.
enum BookingStatus {
  pending,
  confirmed,
  inProgress,
  completed,
  cancelled;

  /// The statuses this one may legally move to.
  Set<BookingStatus> get allowedNext => switch (this) {
    BookingStatus.pending => const {
      BookingStatus.confirmed,
      BookingStatus.cancelled,
    },
    BookingStatus.confirmed => const {
      BookingStatus.inProgress,
      BookingStatus.cancelled,
    },
    BookingStatus.inProgress => const {BookingStatus.completed},
    BookingStatus.completed || BookingStatus.cancelled => const {},
  };

  bool canTransitionTo(BookingStatus next) => allowedNext.contains(next);

  /// Brief: cancel is allowed only while PENDING or CONFIRMED.
  bool get canCancel => canTransitionTo(BookingStatus.cancelled);

  /// No further changes can happen (COMPLETED or CANCELLED).
  bool get isFinal => allowedNext.isEmpty;

  /// Shown under the "Upcoming" tab: everything not yet finished.
  bool get isUpcoming => !isFinal;
}
