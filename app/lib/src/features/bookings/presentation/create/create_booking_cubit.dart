import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/presentation/load_status.dart';
import '../../domain/entities/booking.dart';
import '../../domain/entities/slot.dart';
import '../../domain/repositories/bookings_repository.dart';

class CreateBookingState extends Equatable {
  const CreateBookingState({
    required this.date,
    this.slotsStatus = LoadStatus.initial,
    this.slots = const [],
    this.slotsFailure,
    this.selectedSlot,
    this.submitStatus = LoadStatus.initial,
    this.submitFailure,
    this.booking,
  });

  /// The chosen calendar day, as local midnight (time part is ignored).
  final DateTime date;

  // Step 1–2: the day's slots.
  final LoadStatus slotsStatus;
  final List<Slot> slots;
  final AppFailure? slotsFailure;
  final Slot? selectedSlot;

  // Step 3–4: confirming. Kept separate from the slot loading so a failed
  // booking doesn't wipe the slot list (and vice versa).
  final LoadStatus submitStatus;
  final AppFailure? submitFailure;

  /// Set once the server created it → the page navigates to its detail.
  final Booking? booking;

  bool get canSubmit => selectedSlot != null && !submitStatus.isLoading;

  // Nullable fields take a function so they can be set back to null:
  // copyWith(selectedSlot: () => null). Same trick as ServicesState.
  CreateBookingState copyWith({
    DateTime? date,
    LoadStatus? slotsStatus,
    List<Slot>? slots,
    AppFailure? Function()? slotsFailure,
    Slot? Function()? selectedSlot,
    LoadStatus? submitStatus,
    AppFailure? Function()? submitFailure,
    Booking? Function()? booking,
  }) => CreateBookingState(
    date: date ?? this.date,
    slotsStatus: slotsStatus ?? this.slotsStatus,
    slots: slots ?? this.slots,
    slotsFailure: slotsFailure != null ? slotsFailure() : this.slotsFailure,
    selectedSlot: selectedSlot != null ? selectedSlot() : this.selectedSlot,
    submitStatus: submitStatus ?? this.submitStatus,
    submitFailure: submitFailure != null ? submitFailure() : this.submitFailure,
    booking: booking != null ? booking() : this.booking,
  );

  @override
  List<Object?> get props => [
    date,
    slotsStatus,
    slots,
    slotsFailure,
    selectedSlot,
    submitStatus,
    submitFailure,
    booking,
  ];
}

/// Booking flow for one service: pick date → pick slot → notes → confirm.
/// One instance per screen visit (factory in DI).
class CreateBookingCubit extends Cubit<CreateBookingState> {
  /// [clock] is injectable so tests can fix "today".
  CreateBookingCubit({
    required this._repository,
    required this.serviceId,
    DateTime Function() clock = DateTime.now,
  }) : _clock = clock,
       super(CreateBookingState(date: _dayOf(clock())));

  final BookingsRepository _repository;
  final String serviceId;
  final DateTime Function() _clock;

  /// Bumped on every slots request; a response for an older one is dropped
  /// (user tapped Mon then Tue quickly — Mon's answer must not win).
  int _slotsRequestId = 0;

  /// How far ahead the date picker goes.
  static const bookableDays = 14;

  /// The days offered by the date picker: today + the next 13.
  List<DateTime> get selectableDays {
    final today = _dayOf(_clock());
    return [
      for (var i = 0; i < bookableDays; i++)
        DateTime(today.year, today.month, today.day + i),
    ];
  }

  Future<void> selectDate(DateTime date) async {
    final day = _dayOf(date);
    if (day == state.date && state.slotsStatus != LoadStatus.failure) return;
    emit(state.copyWith(date: day, selectedSlot: () => null));
    await loadSlots();
  }

  /// Also the Retry action of the slots error view.
  Future<void> loadSlots() async {
    final requestId = ++_slotsRequestId;
    emit(
      state.copyWith(
        slotsStatus: LoadStatus.loading,
        slots: const [],
        slotsFailure: () => null,
      ),
    );

    final result = await _repository.getSlots(serviceId, state.date);
    if (isClosed || requestId != _slotsRequestId) return;

    emit(switch (result) {
      Ok(:final value) => state.copyWith(
        slotsStatus: LoadStatus.success,
        slots: value,
      ),
      Err(:final failure) => state.copyWith(
        slotsStatus: LoadStatus.failure,
        slotsFailure: () => failure,
      ),
    });
  }

  void selectSlot(Slot slot) {
    // UI greys these out; the check here keeps the rule in one place.
    if (!slot.isBookableAt(_clock().toUtc())) return;
    emit(state.copyWith(selectedSlot: () => slot, submitFailure: () => null));
  }

  /// Confirm. The server decides; nothing is shown as booked until it
  /// answers (DECISIONS #46).
  Future<void> submit({String? notes}) async {
    final slot = state.selectedSlot;
    if (slot == null || state.submitStatus.isLoading) return;
    emit(
      state.copyWith(
        submitStatus: LoadStatus.loading,
        submitFailure: () => null,
      ),
    );

    final result = await _repository.createBooking(
      slotId: slot.id,
      notes: notes,
    );
    if (isClosed) return;

    switch (result) {
      case Ok(:final value):
        emit(
          state.copyWith(
            submitStatus: LoadStatus.success,
            booking: () => value,
          ),
        );
      case Err(:final failure) when failure is ConflictFailure:
        // 409: someone else took the slot. Show the server's message,
        // drop the selection and reload, so the taken slot appears greyed.
        emit(
          state.copyWith(
            submitStatus: LoadStatus.failure,
            submitFailure: () => failure,
            selectedSlot: () => null,
          ),
        );
        await loadSlots();
      case Err(:final failure):
        // Network / 5xx: keep the selection so the user can just retry.
        emit(
          state.copyWith(
            submitStatus: LoadStatus.failure,
            submitFailure: () => failure,
          ),
        );
    }
  }

  /// Local midnight of [dateTime]'s calendar day.
  static DateTime _dayOf(DateTime dateTime) {
    final local = dateTime.toLocal();
    return DateTime(local.year, local.month, local.day);
  }
}
