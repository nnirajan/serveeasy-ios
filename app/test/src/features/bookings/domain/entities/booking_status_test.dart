import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking_status.dart';

void main() {
  group('BookingStatus transitions', () {
    // The whole state machine as a table: every (from, to) pair is checked,
    // so adding a status or an edge can't silently change the rules.
    const allowed = {
      (BookingStatus.pending, BookingStatus.confirmed),
      (BookingStatus.pending, BookingStatus.cancelled),
      (BookingStatus.confirmed, BookingStatus.inProgress),
      (BookingStatus.confirmed, BookingStatus.cancelled),
      (BookingStatus.inProgress, BookingStatus.completed),
    };

    for (final from in BookingStatus.values) {
      for (final to in BookingStatus.values) {
        final expected = allowed.contains((from, to));
        test(
          '${from.name} → ${to.name} is ${expected ? '' : 'not '}allowed',
          () {
            expect(from.canTransitionTo(to), expected);
          },
        );
      }
    }
  });

  group('canCancel (brief: only PENDING or CONFIRMED)', () {
    test('pending and confirmed can be cancelled', () {
      expect(BookingStatus.pending.canCancel, isTrue);
      expect(BookingStatus.confirmed.canCancel, isTrue);
    });

    test('in progress, completed and cancelled cannot', () {
      expect(BookingStatus.inProgress.canCancel, isFalse);
      expect(BookingStatus.completed.canCancel, isFalse);
      expect(BookingStatus.cancelled.canCancel, isFalse);
    });
  });

  group('isFinal / isUpcoming', () {
    test('completed and cancelled are final, not upcoming', () {
      for (final status in [BookingStatus.completed, BookingStatus.cancelled]) {
        expect(status.isFinal, isTrue, reason: status.name);
        expect(status.isUpcoming, isFalse, reason: status.name);
      }
    });

    test('pending, confirmed and in progress are upcoming', () {
      for (final status in [
        BookingStatus.pending,
        BookingStatus.confirmed,
        BookingStatus.inProgress,
      ]) {
        expect(status.isUpcoming, isTrue, reason: status.name);
      }
    });
  });
}
