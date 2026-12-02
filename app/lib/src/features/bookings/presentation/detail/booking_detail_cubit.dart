import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/presentation/load_status.dart';
import '../../domain/entities/booking.dart';
import '../../domain/repositories/bookings_repository.dart';

class BookingDetailState extends Equatable {
  const BookingDetailState({
    this.status = LoadStatus.initial,
    this.booking,
    this.failure,
    this.cancelStatus = LoadStatus.initial,
    this.cancelFailure,
  });

  /// Loading the booking. Whatever [booking] we have stays visible while
  /// refreshing or after a failed refresh.
  final LoadStatus status;
  final Booking? booking;
  final AppFailure? failure;

  /// The Cancel action — separate, so a failed cancel never hides the
  /// booking and a refresh never hides the cancel error.
  final LoadStatus cancelStatus;
  final AppFailure? cancelFailure;

  /// The rule lives in the domain (BookingStatus.canCancel); the UI only
  /// shows the button when this is true.
  bool get canCancel => booking?.canCancel ?? false;

  BookingDetailState copyWith({
    LoadStatus? status,
    Booking? booking,
    AppFailure? Function()? failure,
    LoadStatus? cancelStatus,
    AppFailure? Function()? cancelFailure,
  }) => BookingDetailState(
    status: status ?? this.status,
    booking: booking ?? this.booking,
    failure: failure != null ? failure() : this.failure,
    cancelStatus: cancelStatus ?? this.cancelStatus,
    cancelFailure: cancelFailure != null ? cancelFailure() : this.cancelFailure,
  );

  @override
  List<Object?> get props => [
    status,
    booking,
    failure,
    cancelStatus,
    cancelFailure,
  ];
}

/// One booking's detail + cancel. One instance per screen visit.
class BookingDetailCubit extends Cubit<BookingDetailState> {
  /// [initial]: the copy from the list or the create flow, shown instantly.
  /// null when opened from a deep link / push tap → spinner until loaded.
  BookingDetailCubit({
    required this._repository,
    required this.bookingId,
    Booking? initial,
  }) : super(BookingDetailState(booking: initial)) {
    // This booking changed elsewhere (e.g. a live WebSocket status) →
    // show the newest copy without a refetch.
    _changesSubscription = _repository.changes
        .where((booking) => booking.id == bookingId)
        .listen((booking) {
          if (booking != state.booking) emit(state.copyWith(booking: booking));
        });
    // Live connection (re)opened: we may have missed a status change while
    // it was down → reload in the background (the booking stays on screen,
    // with a thin progress bar).
    _resyncSubscription = _repository.resynced.listen((_) => unawaited(load()));
  }

  final BookingsRepository _repository;
  final String bookingId;
  late final StreamSubscription<Booking> _changesSubscription;
  late final StreamSubscription<void> _resyncSubscription;

  /// Fresh copy from the API (the repository falls back to the cache
  /// offline). Also the Retry action.
  Future<void> load() async {
    if (state.status.isLoading) return;
    emit(state.copyWith(status: LoadStatus.loading, failure: () => null));

    final result = await _repository.getBooking(bookingId);
    if (isClosed) return;

    emit(switch (result) {
      Ok(:final value) => state.copyWith(
        status: LoadStatus.success,
        booking: value,
      ),
      Err(:final failure) => state.copyWith(
        status: LoadStatus.failure,
        failure: () => failure,
      ),
    });
  }

  /// Called after the user confirmed the dialog. Waits for the server
  /// (DECISIONS #46): the booking only shows CANCELLED once it says so.
  Future<void> cancel() async {
    if (!state.canCancel || state.cancelStatus.isLoading) return;
    emit(
      state.copyWith(
        cancelStatus: LoadStatus.loading,
        cancelFailure: () => null,
      ),
    );

    final result = await _repository.cancelBooking(bookingId);
    if (isClosed) return;

    switch (result) {
      case Ok(:final value):
        // The lists hear about it through `changes` (repository).
        emit(state.copyWith(cancelStatus: LoadStatus.success, booking: value));
      case Err(:final failure) when failure is ConflictFailure:
        // 409: it moved on server-side (e.g. now IN_PROGRESS) while the
        // screen was open. Show why, and reload so the real status shows
        // and the Cancel button disappears.
        emit(
          state.copyWith(
            cancelStatus: LoadStatus.failure,
            cancelFailure: () => failure,
          ),
        );
        await load();
      case Err(:final failure):
        emit(
          state.copyWith(
            cancelStatus: LoadStatus.failure,
            cancelFailure: () => failure,
          ),
        );
    }
  }

  @override
  Future<void> close() async {
    await _changesSubscription.cancel();
    await _resyncSubscription.cancel();
    return super.close();
  }
}
