import 'dart:math';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'http_helpers.dart';
import 'mock_db.dart';

/// `GET /services`, `GET /services/<id>`, `GET /services/<id>/slots`.
class ServicesApi {
  ServicesApi(this._db);

  final MockDb _db;

  void addRoutes(Router router) {
    router
      ..get('/services', _list)
      ..get('/services/<id>', _detail)
      ..get('/services/<id>/slots', _slots);
  }

  /// `?page=1&size=10&q=&category=&min_price=&max_price=&lat=&lng=`
  /// (min/max_price are our extension for the brief's price-range filter.)
  Response _list(Request request) {
    final query = request.url.queryParameters;
    final page = int.tryParse(query['page'] ?? '1');
    final size = int.tryParse(query['size'] ?? '10');
    if (page == null || page < 1 || size == null || size < 1 || size > 50) {
      return errorResponse(400, 'page must be >= 1 and size 1–50.');
    }

    final search = (query['q'] ?? '').trim().toLowerCase();
    final category = (query['category'] ?? '').trim().toLowerCase();
    final minPrice = double.tryParse(query['min_price'] ?? '');
    final maxPrice = double.tryParse(query['max_price'] ?? '');
    final lat = double.tryParse(query['lat'] ?? '');
    final lng = double.tryParse(query['lng'] ?? '');

    var items = _db.services.where((s) {
      final name = (s['name']! as String).toLowerCase();
      final price = s['price']! as double;
      return (search.isEmpty || name.contains(search)) &&
          (category.isEmpty ||
              (s['category']! as String).toLowerCase() == category) &&
          (minPrice == null || price >= minPrice) &&
          (maxPrice == null || price <= maxPrice);
    }).toList();

    // With the user's location: add distance_km and sort nearest first.
    if (lat != null && lng != null) {
      items =
          [
            for (final s in items)
              {...s, 'distance_km': _distanceKm(lat, lng, s)},
          ]..sort(
            (a, b) => (a['distance_km']! as double).compareTo(
              b['distance_km']! as double,
            ),
          );
    }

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
    final service = _db.findServiceById(id);
    if (service == null) return errorResponse(404, 'Service not found.');
    return jsonResponse(service);
  }

  /// `?date=YYYY-MM-DD` → hourly slots 09:00–16:00.
  ///
  /// Hours are in the Mac's local time zone (the simulator uses the same
  /// one), then sent as UTC ISO-8601 like every other timestamp.
  Response _slots(Request request, String id) {
    final service = _db.findServiceById(id);
    if (service == null) return errorResponse(404, 'Service not found.');

    final date = DateTime.tryParse(request.url.queryParameters['date'] ?? '');
    if (date == null) {
      return errorResponse(400, 'date is required (YYYY-MM-DD).');
    }

    final minutes = service['duration_minutes']! as int;
    final now = DateTime.now().toUtc();
    final slots = [
      for (var hour = 9; hour <= 16; hour++)
        _slot(
          service,
          DateTime(date.year, date.month, date.day, hour).toUtc(),
          minutes,
          now,
        ),
    ];
    return jsonResponse({'items': slots});
  }

  Map<String, Object?> _slot(
    Map<String, Object?> service,
    DateTime startsAt,
    int minutes,
    DateTime now,
  ) {
    final serviceId = service['id']! as String;
    final available =
        service['is_active'] == true &&
        startsAt.isAfter(now) &&
        !_db.isSlotTaken(serviceId, startsAt);
    return {
      // Opaque to the app; the server decodes it in POST /bookings.
      'id': MockDb.slotId(serviceId, startsAt),
      'starts_at': startsAt.toIso8601String(),
      'ends_at': startsAt.add(Duration(minutes: minutes)).toIso8601String(),
      'is_available': available,
    };
  }

  /// Great-circle distance (haversine) between the user and the provider.
  double _distanceKm(double lat, double lng, Map<String, Object?> service) {
    final provider = service['provider']! as Map<String, Object?>;
    const earthRadiusKm = 6371.0;
    double rad(double deg) => deg * pi / 180;

    final dLat = rad((provider['lat']! as double) - lat);
    final dLng = rad((provider['lng']! as double) - lng);
    final a =
        pow(sin(dLat / 2), 2) +
        cos(rad(lat)) *
            cos(rad(provider['lat']! as double)) *
            pow(sin(dLng / 2), 2);
    final km = 2 * earthRadiusKm * asin(sqrt(a));
    return double.parse(km.toStringAsFixed(2));
  }
}
