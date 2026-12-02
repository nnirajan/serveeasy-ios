import 'package:equatable/equatable.dart';

import '../../../../core/errors/result.dart';
import '../entities/booking.dart';
import '../entities/booking_status.dart';
import '../entities/slot.dart';

/// The three tabs of "My bookings". Each maps to the API's `?status=` filter.
enum BookingsTab {
  upcoming,
  completed,
  cancelled;

  /// Whether a booking with [status] belongs in this tab. Used to move a
  /// booking between tabs when its status changes live (step 9).
  bool contains(BookingStatus status) => switch (this) {
    BookingsTab.upcoming => status.isUpcoming,
    BookingsTab.completed => status == BookingStatus.completed,
    BookingsTab.cancelled => status == BookingStatus.cancelled,
  };
}

/// One page of a tab (pages start at 1). Same shape as `ServicesPage`.
class BookingsPage extends Equatable {
  const BookingsPage({
    required this.items,
    required this.page,
    required this.hasMore,
    this.savedAt,
  });

  final List<Booking> items;
  final int page;
  final bool hasMore;

  /// Set when the page comes from the offline cache: when it was saved.
  final DateTime? savedAt;

  bool get isFromCache => savedAt != null;

  @override
  List<Object?> get props => [items, page, hasMore, savedAt];
}

/// Bookings: list, detail, create, cancel. Lists are offline-first, like
/// services; **actions (create, cancel) are server-decided** and never
/// faked locally — the server may answer 409 (slot taken / can't cancel).
abstract interface class BookingsRepository {
  /// Every booking this app learns has changed, newest copy each time:
  /// created or cancelled here (step 8), status updates from the WebSocket
  /// (step 9). Lists listen and refresh, so screens never need to know
  /// about each other — they only share this repository.
  ///
  /// Broadcast: any number of listeners; events before listening are lost.
  Stream<Booking> get changes;

  /// Fires after the live connection (re)opens. Changes made while it was
  /// closed were never sent, so screens refetch what they show.
  Stream<void> get resynced;

  /// The last saved copy of this tab's page, or null. Instant.
  BookingsPage? cachedPage(BookingsTab tab, {required int page});

  /// From the API; on success the page is also saved for offline use.
  Future<Result<BookingsPage>> fetchPage(BookingsTab tab, {required int page});

  /// Detail from the API, falling back to the cached copy when offline.
  Future<Result<Booking>> getBooking(String id);

  /// Slots of [serviceId] on the local calendar day [date].
  Future<Result<List<Slot>>> getSlots(String serviceId, DateTime date);

  /// `ConflictFailure` (409) = someone else took the slot first.
  Future<Result<Booking>> createBooking({
    required String slotId,
    String? notes,
  });

  /// `ConflictFailure` (409) = no longer cancellable on the server (e.g. it
  /// moved to IN_PROGRESS while the screen was open).
  Future<Result<Booking>> cancelBooking(String id);
}
