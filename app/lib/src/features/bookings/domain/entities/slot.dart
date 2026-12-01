import 'package:equatable/equatable.dart';

/// A bookable time window for a service, from `GET /services/{id}/slots`.
///
/// Times are kept in **UTC** inside the app and converted to the device's
/// local time only when displayed, so comparisons never mix time zones.
final class Slot extends Equatable {
  const Slot({
    required this.id,
    required this.startsAt,
    required this.endsAt,
    required this.isAvailable,
  });

  /// Sent back in `POST /bookings`. The server re-checks availability and
  /// answers 409 if someone else booked it in the meantime.
  final String id;

  final DateTime startsAt;
  final DateTime endsAt;

  /// `false` = already taken; shown greyed out so the day's schedule is clear.
  final bool isAvailable;

  /// A slot that has already started can't be booked, even if the server
  /// still lists it (e.g. the screen was left open).
  bool isBookableAt(DateTime now) => isAvailable && startsAt.isAfter(now);

  @override
  List<Object?> get props => [id, startsAt, endsAt, isAvailable];
}
