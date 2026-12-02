import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:serveeasy/src/core/errors/app_failure.dart';
import 'package:serveeasy/src/core/errors/result.dart';
import 'package:serveeasy/src/core/logging/app_logger.dart';
import 'package:serveeasy/src/core/realtime/realtime_socket.dart';
import 'package:serveeasy/src/features/bookings/data/bookings_cache.dart';
import 'package:serveeasy/src/features/bookings/data/bookings_repository_impl.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking_status.dart';
import 'package:serveeasy/src/features/bookings/domain/repositories/bookings_repository.dart';

/// Replaces only the network: Dio, interceptors-free here, `runApiCall` and
/// the DioException → AppFailure mapping all run for real.
class _FakeAdapter implements HttpClientAdapter {
  /// Answers a request: `(status, body)`, or throws a DioException.
  Future<(int, Object?)> Function(RequestOptions options) respond = (_) async =>
      (200, null);

  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add('${options.method} ${options.path}');
    final (status, body) = await respond(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _bookingJson({String status = 'CONFIRMED'}) => {
  'id': 'bkg_1',
  'service_id': 'svc_2',
  'service_name': 'Deep house clean',
  'provider_name': 'Sparkle Cleaning Co',
  'price': 189.5,
  'starts_at': '2026-12-04T10:00:00Z',
  'ends_at': '2026-12-04T14:00:00Z',
  'status': status,
  'updated_at': '2026-12-02T09:05:00Z',
  'timeline': [
    {'status': status, 'at': '2026-12-02T09:05:00Z'},
  ],
};

void main() {
  late Directory hiveDir;
  late Box<String> box;
  late BookingsCache cache;
  late _FakeAdapter adapter;
  late BookingsRepositoryImpl repository;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('bookings_test');
    Hive.init(hiveDir.path);
    box = await Hive.openBox<String>('bookings_${hiveDir.hashCode}');
    cache = BookingsCache(box);
    adapter = _FakeAdapter();
    final logger = AppLogger(output: (_) {}); // silent
    repository = BookingsRepositoryImpl(
      dio: Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = adapter,
      cache: cache,
      logger: logger,
      // Never started: these tests don't open a WebSocket.
      socket: RealtimeSocket(
        url: Uri.parse('ws://test'),
        accessToken: ({required afterFailure}) async => null,
        logger: logger,
      ),
    );
  });

  tearDown(() async {
    await repository.onDispose();
    await box.deleteFromDisk();
    await hiveDir.delete(recursive: true);
  });

  DioException offline(RequestOptions options) =>
      DioException.connectionError(requestOptions: options, reason: 'offline');

  group('getBooking', () {
    test('online: returns the booking and saves it for offline use', () async {
      adapter.respond = (_) async => (200, _bookingJson());

      final result = await repository.getBooking('bkg_1');

      expect(result, isA<Ok<Booking>>());
      expect((result as Ok<Booking>).value.status, BookingStatus.confirmed);
      expect(cache.readBooking('bkg_1'), isNotNull);
    });

    test('offline with a saved copy: returns the cached booking', () async {
      await cache.saveBooking(_bookingJson());
      adapter.respond = (options) => throw offline(options);

      final result = await repository.getBooking('bkg_1');

      expect(result, isA<Ok<Booking>>());
      expect((result as Ok<Booking>).value.id, 'bkg_1');
    });

    test('offline with nothing saved: NetworkFailure', () async {
      adapter.respond = (options) => throw offline(options);

      final result = await repository.getBooking('bkg_1');

      expect(result, isA<Err<Booking>>());
      expect((result as Err<Booking>).failure, isA<NetworkFailure>());
    });

    test('a server error is NOT hidden by the cache', () async {
      // Only "no network" falls back; a 404 must reach the UI as is.
      await cache.saveBooking(_bookingJson());
      adapter.respond = (_) async => (404, {'message': 'Not found'});

      final result = await repository.getBooking('bkg_1');

      expect((result as Err<Booking>).failure, isA<NotFoundFailure>());
    });
  });

  group('cancelBooking', () {
    test('success: returns the cancelled booking and announces it', () async {
      adapter.respond = (_) async => (200, _bookingJson(status: 'CANCELLED'));
      // Lists and other screens learn about it only through `changes`.
      final announced = expectLater(
        repository.changes,
        emits(
          isA<Booking>().having(
            (b) => b.status,
            'status',
            BookingStatus.cancelled,
          ),
        ),
      );

      final result = await repository.cancelBooking('bkg_1');

      expect(adapter.requests, ['POST /bookings/bkg_1/cancel']);
      expect((result as Ok<Booking>).value.status, BookingStatus.cancelled);
      await announced;
    });

    test(
      '409 (no longer cancellable): ConflictFailure, nothing announced',
      () async {
        adapter.respond = (_) async =>
            (409, {'message': 'This booking can no longer be cancelled.'});
        final announced = <Booking>[];
        final subscription = repository.changes.listen(announced.add);

        final result = await repository.cancelBooking('bkg_1');

        expect((result as Err<Booking>).failure, isA<ConflictFailure>());
        await Future<void>.delayed(Duration.zero); // let any event arrive
        expect(announced, isEmpty);
        await subscription.cancel();
      },
    );
  });

  group('fetchPage / cachedPage', () {
    test('a fetched page is saved and comes back marked as cached', () async {
      adapter.respond = (_) async => (
        200,
        {
          'items': [_bookingJson()],
          'has_more': false,
        },
      );

      final fetched = await repository.fetchPage(BookingsTab.upcoming, page: 1);
      final cached = repository.cachedPage(BookingsTab.upcoming, page: 1);

      expect((fetched as Ok<BookingsPage>).value.isFromCache, isFalse);
      expect(cached, isNotNull);
      expect(cached!.isFromCache, isTrue);
      expect(cached.items.single.id, 'bkg_1');
    });

    test('a malformed response is not cached', () async {
      adapter.respond = (_) async => (
        200,
        {
          'items': [
            {'id': 'broken'},
          ],
          'has_more': false,
        },
      );

      final result = await repository.fetchPage(BookingsTab.upcoming, page: 1);

      expect((result as Err<BookingsPage>).failure, isA<UnknownFailure>());
      expect(repository.cachedPage(BookingsTab.upcoming, page: 1), isNull);
    });
  });
}
