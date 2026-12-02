import 'dart:async';

import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/realtime/realtime_socket.dart';
import '../domain/entities/booking.dart';
import '../domain/entities/slot.dart';
import '../domain/repositories/bookings_repository.dart';
import 'booking_mappers.dart';
import 'bookings_cache.dart';

/// [BookingsRepository] backed by the REST API and the Hive cache.
///
/// [Disposable]: get_it calls [onDispose] when the container is reset, so
/// the stream controller is always closed.
///
/// Same shape as `ServicesRepositoryImpl`: every call goes through
/// `runApiCall` (DioException → AppFailure), JSON is parsed before it is
/// cached, and a failed cache write never fails the call.
class BookingsRepositoryImpl implements BookingsRepository, Disposable {
  BookingsRepositoryImpl({
    required this._dio,
    required this._cache,
    required this._logger,
    required this._socket,
  }) {
    // The repository only LISTENS; who starts/stops the socket (login,
    // logout, foreground) is decided at the app level.
    _messagesSubscription = _socket.messages.listen(
      (json) => unawaited(_onSocketMessage(json)),
    );
  }

  final Dio _dio;
  final BookingsCache _cache;
  final AppLogger _logger;
  final RealtimeSocket _socket;
  late final StreamSubscription<Map<String, Object?>> _messagesSubscription;

  static const pageSize = 20;

  /// `.broadcast()`: several cubits (one per tab, plus detail screens) can
  /// listen at once. A plain controller allows a single listener only.
  final _changes = StreamController<Booking>.broadcast();

  @override
  Stream<Booking> get changes => _changes.stream;

  @override
  Stream<void> get resynced => _socket.connected;

  @override
  BookingsPage? cachedPage(BookingsTab tab, {required int page}) {
    try {
      final cached = _cache.readPage(tab.name, page);
      if (cached == null) return null;
      return BookingsPage(
        items: bookingsFromJson(cached.items),
        page: page,
        hasMore: cached.hasMore,
        savedAt: cached.savedAt,
      );
    } on Object catch (error) {
      _logger.warning('Ignoring unreadable cached bookings', error: error);
      return null;
    }
  }

  @override
  Future<Result<BookingsPage>> fetchPage(BookingsTab tab, {required int page}) {
    return runApiCall(() async {
      final response = await _dio.get<Map<String, Object?>>(
        '/bookings/me',
        // tab.name is exactly the API's filter: upcoming|completed|cancelled.
        queryParameters: {'status': tab.name, 'page': page, 'size': pageSize},
      );
      final json = response.data ?? const {};
      final items = json['items']! as List<Object?>;
      final hasMore = json['has_more']! as bool;

      // Parse FIRST, so a malformed response is never cached.
      final result = BookingsPage(
        items: bookingsFromJson(items),
        page: page,
        hasMore: hasMore,
      );
      await _saveQuietly(
        () => _cache.savePage(tab.name, page, items: items, hasMore: hasMore),
      );
      return result;
    }, logger: _logger);
  }

  @override
  Future<Result<Booking>> getBooking(String id) async {
    final result = await _bookingCall(
      () => _dio.get<Map<String, Object?>>('/bookings/$id'),
    );

    // Offline → the last saved copy instead of an error.
    if (result case Err(:final failure) when failure is NetworkFailure) {
      final cached = _cache.readBooking(id);
      if (cached != null) return Ok(bookingFromJson(cached));
    }
    return result;
  }

  @override
  Future<Result<List<Slot>>> getSlots(String serviceId, DateTime date) {
    return runApiCall(() async {
      final response = await _dio.get<Map<String, Object?>>(
        '/services/$serviceId/slots',
        queryParameters: {'date': _apiDate(date)},
      );
      final items = (response.data ?? const {})['items']! as List<Object?>;
      return [
        for (final item in items) slotFromJson(item! as Map<String, Object?>),
      ];
    }, logger: _logger);
  }

  // Create and cancel are never cached-and-faked: the server decides
  // (409 = slot taken / no longer cancellable) and the UI waits for it.

  @override
  Future<Result<Booking>> createBooking({
    required String slotId,
    String? notes,
  }) {
    final trimmed = notes?.trim() ?? '';
    return _announce(
      _bookingCall(
        () => _dio.post<Map<String, Object?>>(
          '/bookings',
          data: {'slot_id': slotId, if (trimmed.isNotEmpty) 'notes': trimmed},
        ),
      ),
    );
  }

  @override
  Future<Result<Booking>> cancelBooking(String id) => _announce(
    _bookingCall(() => _dio.post<Map<String, Object?>>('/bookings/$id/cancel')),
  );

  @override
  FutureOr<void> onDispose() async {
    await _messagesSubscription.cancel();
    await _changes.close();
  }

  // ---------------------------------------------------------------------------
  // Live updates (WebSocket)
  // ---------------------------------------------------------------------------

  /// One `{booking_id, status, updated_at}` message from the server.
  ///
  /// - Cached copy + valid transition → apply it locally (no request).
  /// - Older than our copy → ignore (messages can arrive out of order).
  /// - Not cached, or a jump the state machine doesn't allow (we missed a
  ///   step, e.g. PENDING → IN_PROGRESS) → refetch the booking; the server
  ///   is the authority.
  Future<void> _onSocketMessage(Map<String, Object?> json) async {
    final BookingStatusUpdate update;
    try {
      update = bookingStatusUpdateFromJson(json);
    } on Object catch (error) {
      _logger.warning('Ignoring malformed booking update', error: error);
      return;
    }

    final cachedJson = _cache.readBooking(update.bookingId);
    if (cachedJson != null) {
      final cached = bookingFromJson(cachedJson);
      if (!update.at.isAfter(cached.updatedAt)) return; // stale

      final updated = cached.applyStatusUpdate(update.status, update.at);
      if (updated != cached) {
        // Patch the raw JSON the same way the server did, so the cached
        // copy matches what GET /bookings/{id} would now return.
        await _saveQuietly(
          () => _cache.saveBooking({
            ...cachedJson,
            'status': json['status'],
            'updated_at': json['updated_at'],
            'timeline': [
              ...cachedJson['timeline']! as List<Object?>,
              {'status': json['status'], 'at': json['updated_at']},
            ],
          }),
        );
        _emit(updated);
        return;
      }
    }

    // getBooking also saves the fresh copy to the cache.
    if (await getBooking(update.bookingId) case Ok(:final value)) {
      _emit(value);
    }
  }

  void _emit(Booking booking) {
    if (!_changes.isClosed) _changes.add(booking);
  }

  // ---------------------------------------------------------------------------

  /// Shared by detail / create / cancel: all three answer with one booking.
  /// Parse it, save it (so detail works offline), return it.
  Future<Result<Booking>> _bookingCall(
    Future<Response<Map<String, Object?>>> Function() request,
  ) {
    return runApiCall(() async {
      final json = (await request()).data ?? const {};
      final booking = bookingFromJson(json);
      await _saveQuietly(() => _cache.saveBooking(json));
      return booking;
    }, logger: _logger);
  }

  /// Passes [call]'s result through unchanged; on success also tells every
  /// listener of [changes] that this booking changed.
  Future<Result<Booking>> _announce(Future<Result<Booking>> call) async {
    final result = await call;
    if (result case Ok(:final value)) _emit(value);
    return result;
  }

  /// The user picked a *local* calendar day → `YYYY-MM-DD` from its local
  /// fields. (Converting to UTC first could shift it to the previous day.)
  static String _apiDate(DateTime date) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  /// Caching is a bonus: if writing fails, the fresh data is still returned.
  Future<void> _saveQuietly(Future<void> Function() save) async {
    try {
      await save();
    } on Object catch (error) {
      _logger.warning('Could not update the bookings cache', error: error);
    }
  }
}
