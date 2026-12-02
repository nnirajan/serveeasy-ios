// Pigeon definition for the native Core Location module.
//
// Not compiled into the app: Pigeon generates both sides from it.
//   - Dart:  lib/src/core/platform/pigeon/location_api.g.dart
//   - Swift: ios/Runner/Pigeon/LocationApi.g.swift
//
// Regenerate after editing (from app/):
//   fvm dart run pigeon --input pigeons/location_api.dart
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/core/platform/pigeon/location_api.g.dart',
    swiftOut: 'ios/Runner/Pigeon/LocationApi.g.swift',
    // `PigeonError` is already generated in KeychainApi.g.swift; a second
    // copy in the same Swift module would be a duplicate-type error.
    swiftOptions: SwiftOptions(includeErrorClass: false),
    dartPackageName: 'serveeasy',
  ),
)
/// Where the app stands with location access. Maps `CLAuthorizationStatus`
/// plus the device-wide switch, so the UI can say exactly what to do.
enum LocationPermission {
  /// Never asked: calling `requestPermission` shows the system prompt.
  notDetermined,

  /// The user said no (or turned it off in Settings). iOS won't prompt
  /// again; only Settings can change it.
  denied,

  /// Blocked by parental controls / device management; the user can't
  /// change it.
  restricted,

  /// Location Services are switched off for the whole device.
  servicesDisabled,

  /// When-in-use (or always) granted.
  authorized,
}

/// One position reading from `CLLocation`.
class LocationFix {
  LocationFix({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.timestampMillis,
  });

  double latitude;
  double longitude;

  /// Radius of uncertainty (`horizontalAccuracy`), in metres.
  double accuracyMeters;

  /// When it was measured, milliseconds since the Unix epoch (UTC).
  int timestampMillis;
}

/// Request/response calls. Errors arrive in Dart as `PlatformException`
/// with code `PERMISSION_DENIED`, `PERMISSION_RESTRICTED` or
/// `LOCATION_UNAVAILABLE`.
@HostApi()
abstract class LocationHostApi {
  /// Current state, without prompting. Async because checking the
  /// device-wide switch can block, so Swift does it off the main thread.
  @async
  LocationPermission permissionStatus();

  /// Shows the when-in-use prompt if never asked; completes with the
  /// status once the user answers (or immediately if already decided).
  @async
  LocationPermission requestPermission();

  /// A single fresh position (`CLLocationManager.requestLocation`).
  @async
  LocationFix currentLocation();

  /// Opens this app's page in the Settings app (the only place a denied
  /// permission can be turned back on).
  void openSettings();
}

/// Continuous updates. Listening in Dart starts `startUpdatingLocation`;
/// cancelling the subscription stops it (battery). Same error codes,
/// delivered as stream errors.
@EventChannelApi()
abstract class LocationEventApi {
  LocationFix locationUpdates();
}
