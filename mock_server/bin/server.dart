import 'dart:io';

import 'package:serveeasy_mock_server/src/auth.dart';
import 'package:serveeasy_mock_server/src/bookings_api.dart';
import 'package:serveeasy_mock_server/src/http_helpers.dart';
import 'package:serveeasy_mock_server/src/mock_db.dart';
import 'package:serveeasy_mock_server/src/realtime.dart';
import 'package:serveeasy_mock_server/src/services_api.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

/// Mock ServeEasy backend.
///
/// Run from `mock_server/`:  `fvm dart run bin/server.dart`
///
/// Environment variables:
///   PORT                (default 8080)
///   ACCESS_TTL_SECONDS  (default 900 = 15 min)
///   LATENCY_MS          (default 400; simulated network delay)
///
/// `POST /admin/latency {"ms": 1500}` changes LATENCY_MS while running.
///
/// Any request with `?fail=<status>` (e.g. `?fail=500`) returns that error,
/// to demo error states.
Future<void> main() async {
  final env = Platform.environment;
  final port = int.tryParse(env['PORT'] ?? '') ?? 8080;
  final ttlSeconds = int.tryParse(env['ACCESS_TTL_SECONDS'] ?? '') ?? 900;
  // Mutable so it can be changed at runtime (POST /admin/latency).
  var latency = Duration(
    milliseconds: int.tryParse(env['LATENCY_MS'] ?? '') ?? 400,
  );

  final db = MockDb();
  final auth = Auth(db, accessTtl: Duration(seconds: ttlSeconds));
  final realtime = Realtime(db, auth);

  final router = Router()
    ..get('/health', (Request request) => Response.ok('ok'));
  auth.addRoutes(router);
  ServicesApi(db).addRoutes(router);
  BookingsApi(db, auth, realtime).addRoutes(router);
  realtime.addRoutes(router);
  // Demo helper: change the simulated latency without restarting (so tokens
  // and data survive). Body: {"ms": 1500}.
  router.post('/admin/latency', (Request request) async {
    final ms = (await readJsonObject(request))?['ms'];
    if (ms is! int || ms < 0 || ms > 30000) {
      return errorResponse(400, 'ms must be an integer 0–30000.');
    }
    latency = Duration(milliseconds: ms);
    return jsonResponse({'latency_ms': ms});
  });

  // Middleware runs top to bottom before the router (like interceptors).
  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_simulate(() => latency))
      .addMiddleware(auth.requireAuth())
      .addHandler(router.call);

  // anyIPv4 (0.0.0.0) so a real iPhone on the same Wi-Fi can reach the Mac.
  final server = await shelf_io.serve(handler, InternetAddress.anyIPv4, port);
  stdout
    ..writeln('ServeEasy mock server on http://localhost:${server.port}')
    ..writeln(
      'Seeded ${db.services.length} services, ${db.bookings.length} bookings. '
      'Login: ${MockDb.demoEmail} / ${MockDb.demoPassword}',
    );
}

/// Adds network latency (so loading states are visible) and `?fail=<code>`.
Middleware _simulate(Duration Function() latency) => (Handler inner) {
  return (Request request) async {
    final fail = int.tryParse(request.url.queryParameters['fail'] ?? '');
    if (request.url.path != 'ws/bookings') {
      await Future<void>.delayed(latency());
    }
    if (fail != null) return errorResponse(fail, 'Simulated error ($fail).');
    return inner(request);
  };
};
