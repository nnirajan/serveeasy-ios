import 'dart:math';

import 'package:equatable/equatable.dart';

/// A latitude/longitude pair (degrees, WGS 84). Pure Dart (no Flutter), so
/// domain code such as `ServicesQuery` can use it.
class GeoPoint extends Equatable {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  /// Straight-line distance in metres (haversine; Earth as a sphere —
  /// accurate to well under 1% at city scale, which is all we need).
  double distanceTo(GeoPoint other) {
    const earthRadiusMeters = 6371000.0;
    double rad(double degrees) => degrees * pi / 180;
    final dLat = rad(other.latitude - latitude);
    final dLng = rad(other.longitude - longitude);
    final a =
        pow(sin(dLat / 2), 2) +
        cos(rad(latitude)) * cos(rad(other.latitude)) * pow(sin(dLng / 2), 2);
    return 2 * earthRadiusMeters * asin(sqrt(a));
  }

  @override
  List<Object?> get props => [latitude, longitude];
}
