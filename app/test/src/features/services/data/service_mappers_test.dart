import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/src/features/services/data/service_mappers.dart';

/// Same shape as the mock server's `GET /services` items.
Map<String, Object?> serviceJson({
  Object? distanceKm,
  Object? lat = -33.8615,
}) => {
  'id': 'svc_1',
  'name': 'Standard home clean',
  'description': 'Fully insured professionals.',
  'category': 'Cleaning',
  'price': 89.0,
  'duration_minutes': 120,
  'is_active': true,
  'image_url': 'https://example.com/clean.jpg',
  'provider': {
    'id': 'prv_1',
    'name': 'Sparkle Cleaning Co',
    'address': '1 George St, Sydney',
    'lat': lat,
    'lng': 151.208,
  },
  'distance_km': ?distanceKm,
};

void main() {
  group('serviceFromJson', () {
    test('maps fields, units and the nested provider', () {
      final service = serviceFromJson(serviceJson());

      expect(service.id, 'svc_1');
      expect(service.name, 'Standard home clean');
      expect(service.category, 'Cleaning');
      expect(service.priceCents, 8900);
      expect(service.duration, const Duration(hours: 2));
      expect(service.isActive, isTrue);
      expect(service.imageUrl, 'https://example.com/clean.jpg');
      expect(service.provider.name, 'Sparkle Cleaning Co');
      expect(service.provider.latitude, -33.8615);
      expect(service.provider.longitude, 151.208);
    });

    test('distance is only set when the API sends it (sort by distance)', () {
      expect(serviceFromJson(serviceJson()).distanceKm, isNull);
      expect(serviceFromJson(serviceJson(distanceKm: 0.84)).distanceKm, 0.84);
    });

    test('integer JSON numbers are accepted where doubles are expected', () {
      // JSON has no int/double distinction: `-33` may arrive as an int.
      final service = serviceFromJson(serviceJson(lat: -33, distanceKm: 2));

      expect(service.provider.latitude, -33.0);
      expect(service.distanceKm, 2.0);
    });
  });
}
