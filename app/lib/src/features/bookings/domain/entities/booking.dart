import 'package:equatable/equatable.dart';

import 'booking_status.dart';

/// A customer's booking of one service slot.
///
/// Holds a small snapshot of the service (name, provider, price) so the
/// bookings list can render without fetching every service, and so the
/// booking still shows what was booked even if the service changes later.
final class Booking extends Equatable {
  const Booking({
    required this.id,
    required this.serviceId,
    required this.serviceName,
    required this.providerName,
    required this.priceCents,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    required this.updatedAt,
    required this.timeline,
    this.notes,
  });

  final String id;
  final String serviceId;
  final String serviceName;
  final String providerName;

  /// Price at the time of booking, in cents (see `Service.priceCents`).
  final int priceCents;

  /// UTC, like every `DateTime` in the domain.
  final DateTime startsAt;
  final DateTime endsAt;

  final BookingStatus status;

  /// When [status] last changed (server time). Used to drop stale updates.
  final DateTime updatedAt;

  /// Every status the booking has had, oldest first — the detail screen's
  /// timeline (e.g. PENDING 09:00 → CONFIRMED 09:05).
  final List<BookingStatusChange> timeline;

  final String? notes;

  bool get canCancel => status.canCancel;

  /// Applies a live status change (WebSocket / push) and returns the updated
  /// booking — or `this`, unchanged, if the update must be ignored:
  ///
  /// - **stale**: not newer than what we have (events can arrive out of
  ///   order, or be replayed after a reconnect);
  /// - **impossible**: not an allowed transition (e.g. COMPLETED → CONFIRMED).
  ///
  /// Returning `this` means the cubit emits an equal state and the UI
  /// doesn't rebuild.
  Booking applyStatusUpdate(BookingStatus next, DateTime at) {
    if (!at.isAfter(updatedAt)) return this;
    if (!status.canTransitionTo(next)) return this;

    return Booking(
      id: id,
      serviceId: serviceId,
      serviceName: serviceName,
      providerName: providerName,
      priceCents: priceCents,
      startsAt: startsAt,
      endsAt: endsAt,
      status: next,
      updatedAt: at,
      timeline: List.unmodifiable([
        ...timeline,
        BookingStatusChange(status: next, at: at),
      ]),
      notes: notes,
    );
  }

  @override
  List<Object?> get props => [
    id,
    serviceId,
    serviceName,
    providerName,
    priceCents,
    startsAt,
    endsAt,
    status,
    updatedAt,
    timeline,
    notes,
  ];
}

/// One entry in a booking's status timeline.
final class BookingStatusChange extends Equatable {
  const BookingStatusChange({required this.status, required this.at});

  final BookingStatus status;
  final DateTime at;

  @override
  List<Object?> get props => [status, at];
}
