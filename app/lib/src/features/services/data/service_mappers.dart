import '../domain/entities/service.dart';
import '../domain/entities/service_provider.dart';

// JSON → domain for the services API. The only place that knows its field
// names and units; the domain gets cents, Duration and doubles.
//
// Strict (`!` + `as`): a malformed item throws, and `runApiCall` turns it
// into a logged UnknownFailure. Numbers are read as `num` and converted,
// because JSON doesn't distinguish 45 from 45.0.

Service serviceFromJson(Map<String, Object?> json) => Service(
  id: json['id']! as String,
  name: json['name']! as String,
  description: json['description']! as String,
  category: json['category']! as String,
  // API sends a decimal (45.5); the domain uses integer cents (4550).
  // Converted once, here; .round() absorbs float error (45.49999…).
  priceCents: ((json['price']! as num) * 100).round(),
  duration: Duration(minutes: json['duration_minutes']! as int),
  isActive: json['is_active']! as bool,
  provider: providerFromJson(json['provider']! as Map<String, Object?>),
  imageUrl: json['image_url'] as String?,
  // Only present when the list was requested with the user's location.
  distanceKm: (json['distance_km'] as num?)?.toDouble(),
);

ServiceProvider providerFromJson(Map<String, Object?> json) => ServiceProvider(
  id: json['id']! as String,
  name: json['name']! as String,
  address: json['address']! as String,
  latitude: (json['lat']! as num).toDouble(),
  longitude: (json['lng']! as num).toDouble(),
);

/// `{"items": [...]}` → services. Shared by the list and the cache.
List<Service> servicesFromJson(List<Object?> items) => [
  for (final item in items) serviceFromJson(item! as Map<String, Object?>),
];
