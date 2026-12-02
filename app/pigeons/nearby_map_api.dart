// Pigeon definition for the native MapKit platform view.
//
// Not compiled into the app: Pigeon generates both sides from it.
//   - Dart:  lib/src/core/platform/pigeon/nearby_map_api.g.dart
//   - Swift: ios/Runner/Pigeon/NearbyMapApi.g.swift
//
// Regenerate after editing (from app/):
//   fvm dart run pigeon --input pigeons/nearby_map_api.dart
//
// One channel pair PER MAP: both sides pass the platform view id as
// `messageChannelSuffix`, so two maps on screen never get each other's
// pins or taps.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/core/platform/pigeon/nearby_map_api.g.dart',
    swiftOut: 'ios/Runner/Pigeon/NearbyMapApi.g.swift',
    // PigeonError already lives in KeychainApi.g.swift (same Swift module).
    swiftOptions: SwiftOptions(includeErrorClass: false),
    dartPackageName: 'serveeasy',
  ),
)
/// One annotation on the map: a service provider.
class MapPin {
  MapPin({
    required this.id,
    required this.title,
    required this.latitude,
    required this.longitude,
    this.subtitle,
    this.category,
  });

  /// Sent back in `onPinTapped`, so Flutter knows which item was tapped.
  String id;
  String title;
  String? subtitle;
  double latitude;
  double longitude;

  /// Server category (e.g. "Plumbing"). Swift picks the pin's SF Symbol;
  /// unknown or null → a generic pin.
  String? category;
}

/// Flutter → Swift: what to show.
@HostApi()
abstract class NearbyMapHostApi {
  /// Replaces all pins. The first non-empty call also zooms to fit them.
  void setPins(List<MapPin> pins);

  /// MapKit's own blue dot. Only turn on once location access is granted.
  void setShowsUserLocation(bool shows);

  /// Animates the camera to a point, showing about [spanMeters] across.
  void focus(double latitude, double longitude, double spanMeters);

  /// Highlights a pin (e.g. tapped in the list), or clears with null.
  void selectPin(String? id);
}

/// Swift → Flutter: what the user did.
@FlutterApi()
abstract class NearbyMapFlutterApi {
  /// The user tapped a pin's callout / selected it.
  void onPinTapped(String id);
}
