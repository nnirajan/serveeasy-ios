import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:serveeasy/src/core/errors/app_failure.dart';
import 'package:serveeasy/src/core/errors/result.dart';
import 'package:serveeasy/src/core/presentation/load_status.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking_status.dart';
import 'package:serveeasy/src/features/bookings/domain/repositories/bookings_repository.dart';
import 'package:serveeasy/src/features/bookings/presentation/detail/booking_detail_cubit.dart';

class _MockRepository extends Mock implements BookingsRepository {}

Booking _booking(BookingStatus status) => Booking(
  id: 'bkg_1',
  serviceId: 'svc_2',
  serviceName: 'Deep house clean',
  providerName: 'Sparkle Cleaning Co',
  priceCents: 18950,
  startsAt: DateTime.utc(2026, 12, 4, 10),
  endsAt: DateTime.utc(2026, 12, 4, 14),
  status: status,
  updatedAt: DateTime.utc(2026, 12, 2, 9),
  timeline: const [],
);

void main() {
  late _MockRepository repository;
  late StreamController<Booking> changes;

  final pending = _booking(BookingStatus.pending);
  final cancelled = _booking(BookingStatus.cancelled);
  final inProgress = _booking(BookingStatus.inProgress);
  const conflict = ConflictFailure('This booking can no longer be cancelled.');

  setUp(() {
    repository = _MockRepository();
    changes = StreamController<Booking>.broadcast();
    when(() => repository.changes).thenAnswer((_) => changes.stream);
    when(() => repository.resynced).thenAnswer((_) => const Stream.empty());
  });

  tearDown(() => changes.close());

  BookingDetailCubit build(Booking initial) => BookingDetailCubit(
    repository: repository,
    bookingId: 'bkg_1',
    initial: initial,
  );

  group('cancel', () {
    blocTest<BookingDetailCubit, BookingDetailState>(
      'success: spinner, then the server\'s CANCELLED copy',
      setUp: () =>
          when(() => repository.cancelBooking('bkg_1'))
              .thenAnswer((_) async => Ok(cancelled)),
      build: () => build(pending),
      act: (cubit) => cubit.cancel(),
      expect: () => [
        BookingDetailState(booking: pending, cancelStatus: LoadStatus.loading),
        BookingDetailState(
          booking: cancelled,
          cancelStatus: LoadStatus.success,
        ),
      ],
    );

    blocTest<BookingDetailCubit, BookingDetailState>(
      '409: shows why, then reloads so the real status (and no Cancel) shows',
      setUp: () {
        when(() => repository.cancelBooking('bkg_1'))
            .thenAnswer((_) async => const Err(conflict));
        // Meanwhile the provider started the job on the server.
        when(() => repository.getBooking('bkg_1'))
            .thenAnswer((_) async => Ok(inProgress));
      },
      build: () => build(pending),
      act: (cubit) => cubit.cancel(),
      expect: () => [
        BookingDetailState(booking: pending, cancelStatus: LoadStatus.loading),
        BookingDetailState(
          booking: pending,
          cancelStatus: LoadStatus.failure,
          cancelFailure: conflict,
        ),
        BookingDetailState(
          booking: pending,
          status: LoadStatus.loading,
          cancelStatus: LoadStatus.failure,
          cancelFailure: conflict,
        ),
        BookingDetailState(
          booking: inProgress,
          status: LoadStatus.success,
          cancelStatus: LoadStatus.failure,
          cancelFailure: conflict,
        ),
      ],
      verify: (cubit) => expect(cubit.state.canCancel, isFalse),
    );

    blocTest<BookingDetailCubit, BookingDetailState>(
      'offline: shows the error, keeps the booking, does not reload',
      setUp: () =>
          when(() => repository.cancelBooking('bkg_1'))
              .thenAnswer((_) async => const Err(NetworkFailure())),
      build: () => build(pending),
      act: (cubit) => cubit.cancel(),
      expect: () => [
        BookingDetailState(booking: pending, cancelStatus: LoadStatus.loading),
        BookingDetailState(
          booking: pending,
          cancelStatus: LoadStatus.failure,
          cancelFailure: const NetworkFailure(),
        ),
      ],
      verify: (_) => verifyNever(() => repository.getBooking(any())),
    );

    blocTest<BookingDetailCubit, BookingDetailState>(
      'not cancellable (IN_PROGRESS): nothing happens, no request',
      build: () => build(inProgress),
      act: (cubit) => cubit.cancel(),
      expect: () => <BookingDetailState>[],
      verify: (_) => verifyNever(() => repository.cancelBooking(any())),
    );

    blocTest<BookingDetailCubit, BookingDetailState>(
      'a second tap while cancelling is ignored (one request)',
      setUp: () =>
          when(() => repository.cancelBooking('bkg_1')).thenAnswer((_) async {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            return Ok(cancelled);
          }),
      build: () => build(pending),
      act: (cubit) async {
        // Not awaited: the second tap arrives while the first is in flight.
        unawaited(cubit.cancel());
        await cubit.cancel();
      },
      wait: const Duration(milliseconds: 20),
      verify: (_) => verify(() => repository.cancelBooking('bkg_1')).called(1),
    );
  });

  group('live changes', () {
    blocTest<BookingDetailCubit, BookingDetailState>(
      'a change to THIS booking (WebSocket) updates the screen',
      build: () => build(pending),
      act: (_) => changes
        ..add(_booking(BookingStatus.confirmed))
        // Another booking: ignored.
        ..add(
          Booking(
            id: 'bkg_other',
            serviceId: 'svc_9',
            serviceName: 'Other',
            providerName: 'Other',
            priceCents: 1,
            startsAt: DateTime.utc(2026),
            endsAt: DateTime.utc(2026),
            status: BookingStatus.cancelled,
            updatedAt: DateTime.utc(2026),
            timeline: const [],
          ),
        ),
      expect: () => [
        BookingDetailState(booking: _booking(BookingStatus.confirmed)),
      ],
    );
  });
}
