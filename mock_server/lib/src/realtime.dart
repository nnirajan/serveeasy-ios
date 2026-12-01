import 'dart:async';
import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'auth.dart';
import 'http_helpers.dart';
import 'mock_db.dart';

/// Booking status changes + the `/ws/bookings` WebSocket that broadcasts them.
///
/// Every status change (cancel, admin, auto-confirm) goes through
/// [changeStatus], which updates the booking and pushes
/// `{booking_id, status, updated_at}` to that user's open sockets.
class Realtime {
  Realtime(this._db, this._auth);

  final MockDb _db;
  final Auth _auth;

  /// Open sockets -> the user they belong to.
  final _clients = <WebSocketChannel, String>{};

  /// Server-side copy of the state machine: the server is the authority.
  static const allowedNext = {
    'PENDING': {'CONFIRMED', 'CANCELLED'},
    'CONFIRMED': {'IN_PROGRESS', 'CANCELLED'},
    'IN_PROGRESS': {'COMPLETED'},
  };

  void addRoutes(Router router) {
    router
      ..get('/ws/bookings', _connect)
      // Demo helper: change any booking's status, e.g.
      // curl -X POST localhost:8080/admin/bookings/bkg_2/status \
      //   -H 'content-type: application/json' -d '{"status":"IN_PROGRESS"}'
      ..post('/admin/bookings/<id>/status', _adminChangeStatus);
  }

  bool canTransition(String from, String to) =>
      allowedNext[from]?.contains(to) ?? false;

  /// Applies a status change and notifies the owner's sockets.
  void changeStatus(Map<String, Object?> booking, String status) {
    final at = DateTime.now().toUtc().toIso8601String();
    booking['status'] = status;
    booking['updated_at'] = at;
    (booking['timeline']! as List<Object?>).add({'status': status, 'at': at});

    final message = jsonEncode({
      'booking_id': booking['id'],
      'status': status,
      'updated_at': at,
    });
    _clients.forEach((socket, userId) {
      if (userId == booking['user_id']) socket.sink.add(message);
    });
  }

  /// Simulates the provider accepting a new booking a few seconds later, so a
  /// live PENDING → CONFIRMED change can be seen without any manual step.
  void scheduleAutoConfirm(Map<String, Object?> booking) {
    Timer(const Duration(seconds: 8), () {
      if (booking['status'] == 'PENDING') changeStatus(booking, 'CONFIRMED');
    });
  }

  /// Upgrades to a WebSocket. requireAuth has already checked the token.
  Future<Response> _connect(Request request) async {
    final userId = _auth.userIdFor(request)!;
    final handler = webSocketHandler((WebSocketChannel socket, String? _) {
      _clients[socket] = userId;
      socket.stream.listen(
        (_) {}, // the client doesn't send anything we need
        onDone: () => _clients.remove(socket),
        onError: (Object _) => _clients.remove(socket),
      );
    }, pingInterval: const Duration(seconds: 20));
    return handler(request);
  }

  Future<Response> _adminChangeStatus(Request request, String id) async {
    final booking = _db.findBookingById(id);
    if (booking == null) return errorResponse(404, 'Booking not found.');

    final body = await readJsonObject(request);
    final status = body?['status'];
    if (status is! String) return errorResponse(400, 'status is required.');
    if (!canTransition(booking['status']! as String, status)) {
      return errorResponse(
        409,
        'Cannot change ${booking['status']} to $status.',
      );
    }
    changeStatus(booking, status);
    return jsonResponse(booking);
  }
}
