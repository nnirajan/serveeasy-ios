import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking_status.dart';

void main() {
  final created = DateTime.utc(2026, 12, 2, 9);

  Booking booking({BookingStatus status = BookingStatus.pending}) => Booking(
    id: 'bkg_1',
    serviceId: 'svc_1',
    serviceName: 'Deep house clean',
    providerName: 'Sparkle Cleaning Co',
    priceCents: 18950,
    startsAt: DateTime.utc(2026, 12, 4, 10),
    endsAt: DateTime.utc(2026, 12, 4, 14),
    status: status,
    updatedAt: created,
    timeline: [BookingStatusChange(status: status, at: created)],
  );

  group('applyStatusUpdate (live WebSocket / push changes)', () {
    test('a newer, allowed change updates status, time and timeline', () {
      final later = created.add(const Duration(minutes: 5));

      final updated = booking().applyStatusUpdate(
        BookingStatus.confirmed,
        later,
      );

      expect(updated.status, BookingStatus.confirmed);
      expect(updated.updatedAt, later);
      expect(
        updated.timeline.last,
        BookingStatusChange(status: BookingStatus.confirmed, at: later),
      );
      expect(updated.timeline, hasLength(2));
    });

    test('a stale change (not newer) is ignored', () {
      final original = booking();

      // Same time and older: e.g. replayed after a reconnect.
      expect(
        original.applyStatusUpdate(BookingStatus.confirmed, created),
        same(original),
      );
      expect(
        original.applyStatusUpdate(
          BookingStatus.confirmed,
          created.subtract(const Duration(minutes: 1)),
        ),
        same(original),
      );
    });

    test('an impossible change is ignored (state machine wins)', () {
      final completed = booking(status: BookingStatus.completed);

      expect(
        completed.applyStatusUpdate(
          BookingStatus.confirmed,
          created.add(const Duration(hours: 1)),
        ),
        same(completed),
      );
    });

    test('canCancel follows the status rule', () {
      expect(booking().canCancel, isTrue);
      expect(booking(status: BookingStatus.inProgress).canCancel, isFalse);
    });
  });
}
