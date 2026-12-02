import '../domain/entities/booking.dart';
import '../domain/entities/booking_status.dart';
import '../domain/entities/slot.dart';

// JSON → domain for the bookings API (same rules as service_mappers.dart):
// strict `!` + `as`, so a malformed item throws and `runApiCall` turns it
// into a logged UnknownFailure. Every timestamp becomes UTC here.

Booking bookingFromJson(Map<String, Object?> json) => Booking(
  id: json['id']! as String,
  serviceId: json['service_id']! as String,
  serviceName: json['service_name']! as String,
  providerName: json['provider_name']! as String,
  // Decimal price → integer cents, as in serviceFromJson (DECISIONS #32).
  priceCents: ((json['price']! as num) * 100).round(),
  startsAt: _utc(json['starts_at']),
  endsAt: _utc(json['ends_at']),
  status: bookingStatusFromJson(json['status']! as String),
  updatedAt: _utc(json['updated_at']),
  // unmodifiable: the domain treats the timeline as a value, never mutated.
  timeline: List.unmodifiable([
    for (final entry in json['timeline']! as List<Object?>)
      _statusChangeFromJson(entry! as Map<String, Object?>),
  ]),
  notes: json['notes'] as String?,
);

/// `{"items": [...]}` → bookings. Shared by the list and the cache.
List<Booking> bookingsFromJson(List<Object?> items) => [
  for (final item in items) bookingFromJson(item! as Map<String, Object?>),
];

Slot slotFromJson(Map<String, Object?> json) => Slot(
  id: json['id']! as String,
  startsAt: _utc(json['starts_at']),
  endsAt: _utc(json['ends_at']),
  isAvailable: json['is_available']! as bool,
);

/// `"IN_PROGRESS"` → [BookingStatus.inProgress]. Public because the
/// WebSocket messages (step 9) carry the same strings.
///
/// An unknown status throws instead of guessing: showing a booking in the
/// wrong state (e.g. offering Cancel) is worse than an error.
BookingStatus bookingStatusFromJson(String value) => switch (value) {
  'PENDING' => BookingStatus.pending,
  'CONFIRMED' => BookingStatus.confirmed,
  'IN_PROGRESS' => BookingStatus.inProgress,
  'COMPLETED' => BookingStatus.completed,
  'CANCELLED' => BookingStatus.cancelled,
  _ => throw FormatException('Unknown booking status', value),
};

/// A WebSocket message: `{booking_id, status, updated_at}`. A record, not a
/// domain class: it only lives between the socket and the repository.
typedef BookingStatusUpdate = ({
  String bookingId,
  BookingStatus status,
  DateTime at,
});

BookingStatusUpdate bookingStatusUpdateFromJson(Map<String, Object?> json) => (
  bookingId: json['booking_id']! as String,
  status: bookingStatusFromJson(json['status']! as String),
  at: _utc(json['updated_at']),
);

BookingStatusChange _statusChangeFromJson(Map<String, Object?> json) =>
    BookingStatusChange(
      status: bookingStatusFromJson(json['status']! as String),
      at: _utc(json['at']),
    );

/// ISO-8601 string → UTC `DateTime`. `.toUtc()` also covers an API that
/// sends an offset (`+05:45`) instead of `Z`.
DateTime _utc(Object? value) => DateTime.parse(value! as String).toUtc();
