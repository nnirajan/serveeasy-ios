import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'auth.dart';
import 'http_helpers.dart';
import 'mock_db.dart';
import 'realtime.dart';

/// Create / list / detail / cancel bookings, and push-token registration.
class BookingsApi {
  BookingsApi(this._db, this._auth, this._realtime);

  final MockDb _db;
  final Auth _auth;
  final Realtime _realtime;

  void addRoutes(Router router) {
    router
      ..post('/bookings', _create)
      ..get('/bookings/me', _mine)
      ..get('/bookings/<id>', _detail)
      ..post('/bookings/<id>/cancel', _cancel)
      ..post('/devices', _registerDevice);
  }

  /// Body: `{"slot_id": "...", "notes": "..."}`.
  Future<Response> _create(Request request) async {
    final userId = _auth.userIdFor(request)!;
    final body = await readJsonObject(request);
    final slot = MockDb.parseSlotId(body?['slot_id'] as String? ?? '');
    final notes = (body?['notes'] as String? ?? '').trim();
    if (slot == null) {
      return errorResponse(
        400,
        'A valid slot is required.',
        errors: {'slot_id': 'Pick a time slot.'},
      );
    }
    if (notes.length > 500) {
      return errorResponse(
        400,
        'Notes are too long.',
        errors: {'notes': 'Max 500 characters.'},
      );
    }

    final service = _db.findServiceById(slot.serviceId);
    if (service == null) return errorResponse(404, 'Service not found.');
    if (service['is_active'] != true) {
      return errorResponse(409, 'This service is no longer available.');
    }
    if (!slot.startsAt.isAfter(DateTime.now().toUtc())) {
      return errorResponse(400, 'This time slot has already passed.');
    }
    // The double-booking check: someone else got this slot first.
    if (_db.isSlotTaken(slot.serviceId, slot.startsAt)) {
      return errorResponse(
        409,
        'Sorry, this slot was just booked by someone else. '
        'Please pick another time.',
      );
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final provider = service['provider']! as Map<String, Object?>;
    final minutes = service['duration_minutes']! as int;
    final booking = <String, Object?>{
      'id': _db.newId('bkg'),
      'user_id': userId,
      'service_id': service['id'],
      'service_name': service['name'],
      'provider_name': provider['name'],
      'price': service['price'],
      'starts_at': slot.startsAt.toIso8601String(),
      'ends_at': slot.startsAt
          .add(Duration(minutes: minutes))
          .toIso8601String(),
      'status': 'PENDING',
      'updated_at': now,
      'notes': notes.isEmpty ? null : notes,
      'timeline': <Object?>[
        {'status': 'PENDING', 'at': now},
      ],
    };
    _db.bookings.add(booking);
    _realtime.scheduleAutoConfirm(booking);
    return jsonResponse(booking, status: 201);
  }

  /// `?status=upcoming|completed|cancelled&page=1&size=20`
  Response _mine(Request request) {
    final userId = _auth.userIdFor(request)!;
    final query = request.url.queryParameters;
    final page = int.tryParse(query['page'] ?? '1') ?? 0;
    final size = int.tryParse(query['size'] ?? '20') ?? 0;
    if (page < 1 || size < 1 || size > 50) {
      return errorResponse(400, 'page must be >= 1 and size 1–50.');
    }

    final statuses = switch (query['status']?.toLowerCase()) {
      null || '' => null,
      'upcoming' => {'PENDING', 'CONFIRMED', 'IN_PROGRESS'},
      'completed' => {'COMPLETED'},
      'cancelled' => {'CANCELLED'},
      _ => const <String>{},
    };
    if (statuses != null && statuses.isEmpty) {
      return errorResponse(
        400,
        'status must be upcoming, completed or cancelled.',
      );
    }

    final upcoming = query['status']?.toLowerCase() == 'upcoming';
    final items =
        _db.bookings
            .where(
              (b) =>
                  b['user_id'] == userId &&
                  (statuses == null || statuses.contains(b['status'])),
            )
            .toList()
          // Upcoming: soonest first. History: most recent first.
          ..sort((a, b) {
            final byStart = (a['starts_at']! as String).compareTo(
              b['starts_at']! as String,
            );
            return upcoming ? byStart : -byStart;
          });

    final start = (page - 1) * size;
    final pageItems = items.skip(start).take(size).toList();
    return jsonResponse({
      'items': pageItems,
      'page': page,
      'size': size,
      'total': items.length,
      'has_more': start + pageItems.length < items.length,
    });
  }

  Response _detail(Request request, String id) {
    final booking = _ownBooking(request, id);
    if (booking == null) return errorResponse(404, 'Booking not found.');
    return jsonResponse(booking);
  }

  Response _cancel(Request request, String id) {
    final booking = _ownBooking(request, id);
    if (booking == null) return errorResponse(404, 'Booking not found.');
    // Server enforces the same rule as the app (only PENDING/CONFIRMED).
    if (!_realtime.canTransition(booking['status']! as String, 'CANCELLED')) {
      return errorResponse(
        409,
        'This booking can no longer be cancelled '
        '(status: ${booking['status']}).',
      );
    }
    _realtime.changeStatus(booking, 'CANCELLED');
    return jsonResponse(booking);
  }

  /// Body: `{"token": "<APNs device token hex>", "platform": "ios"}`.
  Future<Response> _registerDevice(Request request) async {
    final body = await readJsonObject(request);
    final token = body?['token'];
    if (token is! String || token.isEmpty) {
      return errorResponse(400, 'token is required.');
    }
    _db.devices[token] = _auth.userIdFor(request)!;
    return Response(204);
  }

  /// Another user's booking is reported as 404, not 403, so ids can't be
  /// probed.
  Map<String, Object?>? _ownBooking(Request request, String id) {
    final booking = _db.findBookingById(id);
    return booking?['user_id'] == _auth.userIdFor(request) ? booking : null;
  }
}
