import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/src/features/bookings/data/booking_mappers.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking_status.dart';

/// Same shape as the mock server's `GET /bookings/{id}`.
Map<String, Object?> bookingJson({
  String status = 'CONFIRMED',
  Object? price = 189.5,
  String startsAt = '2026-12-04T10:00:00Z',
  String? notes,
}) => {
  'id': 'bkg_1',
  'service_id': 'svc_2',
  'service_name': 'Deep house clean',
  'provider_name': 'Sparkle Cleaning Co',
  'price': price,
  'starts_at': startsAt,
  'ends_at': '2026-12-04T14:00:00Z',
  'status': status,
  'updated_at': '2026-12-02T09:05:00Z',
  'timeline': [
    {'status': 'PENDING', 'at': '2026-12-02T09:00:00Z'},
    {'status': status, 'at': '2026-12-02T09:05:00Z'},
  ],
  'notes': ?notes,
};

void main() {
  group('bookingFromJson', () {
    test('maps every field into the domain', () {
      final booking = bookingFromJson(bookingJson(notes: 'Gate code 1234'));

      expect(booking.id, 'bkg_1');
      expect(booking.serviceId, 'svc_2');
      expect(booking.serviceName, 'Deep house clean');
      expect(booking.providerName, 'Sparkle Cleaning Co');
      expect(booking.status, BookingStatus.confirmed);
      expect(booking.startsAt, DateTime.utc(2026, 12, 4, 10));
      expect(booking.endsAt, DateTime.utc(2026, 12, 4, 14));
      expect(booking.updatedAt, DateTime.utc(2026, 12, 2, 9, 5));
      expect(booking.notes, 'Gate code 1234');
      expect(booking.timeline, [
        BookingStatusChange(
          status: BookingStatus.pending,
          at: DateTime.utc(2026, 12, 2, 9),
        ),
        BookingStatusChange(
          status: BookingStatus.confirmed,
          at: DateTime.utc(2026, 12, 2, 9, 5),
        ),
      ]);
    });

    test('decimal price becomes integer cents (no float error)', () {
      expect(bookingFromJson(bookingJson(price: 189.5)).priceCents, 18950);
      // 0.1 + 0.2 style trap: 45.99 * 100 = 4598.999… → rounded.
      expect(bookingFromJson(bookingJson(price: 45.99)).priceCents, 4599);
      // JSON doesn't distinguish 89 from 89.0.
      expect(bookingFromJson(bookingJson(price: 89)).priceCents, 8900);
    });

    test('a time with an offset is converted to UTC', () {
      final booking = bookingFromJson(
        bookingJson(startsAt: '2026-12-04T15:45:00+05:45'),
      );

      expect(booking.startsAt.isUtc, isTrue);
      expect(booking.startsAt, DateTime.utc(2026, 12, 4, 10));
    });

    test('missing notes is null', () {
      expect(bookingFromJson(bookingJson()).notes, isNull);
    });

    test('the timeline is read-only (a value, never mutated)', () {
      final booking = bookingFromJson(bookingJson());

      expect(
        () => booking.timeline.add(
          BookingStatusChange(
            status: BookingStatus.completed,
            at: DateTime.utc(2026),
          ),
        ),
        throwsUnsupportedError,
      );
    });

    test('a missing required field throws (caught as UnknownFailure)', () {
      final json = bookingJson()..remove('service_name');

      expect(() => bookingFromJson(json), throwsA(isA<TypeError>()));
    });
  });

  group('bookingStatusFromJson', () {
    test('maps every API status string', () {
      expect(bookingStatusFromJson('PENDING'), BookingStatus.pending);
      expect(bookingStatusFromJson('CONFIRMED'), BookingStatus.confirmed);
      expect(bookingStatusFromJson('IN_PROGRESS'), BookingStatus.inProgress);
      expect(bookingStatusFromJson('COMPLETED'), BookingStatus.completed);
      expect(bookingStatusFromJson('CANCELLED'), BookingStatus.cancelled);
    });

    test('an unknown status throws instead of guessing', () {
      // Showing a booking in the wrong state (e.g. offering Cancel) would be
      // worse than an error.
      expect(() => bookingStatusFromJson('ON_HOLD'), throwsFormatException);
    });
  });

  group('bookingStatusUpdateFromJson (WebSocket message)', () {
    test('parses id, status and UTC time', () {
      final update = bookingStatusUpdateFromJson({
        'booking_id': 'bkg_1',
        'status': 'IN_PROGRESS',
        'updated_at': '2026-12-04T10:00:00Z',
      });

      expect(update.bookingId, 'bkg_1');
      expect(update.status, BookingStatus.inProgress);
      expect(update.at, DateTime.utc(2026, 12, 4, 10));
    });
  });

  group('slotFromJson', () {
    test('maps availability and UTC times', () {
      final slot = slotFromJson({
        'id': 'slot_1',
        'starts_at': '2026-12-04T10:00:00Z',
        'ends_at': '2026-12-04T11:00:00Z',
        'is_available': false,
      });

      expect(slot.id, 'slot_1');
      expect(slot.isAvailable, isFalse);
      expect(slot.startsAt, DateTime.utc(2026, 12, 4, 10));
    });
  });
}
