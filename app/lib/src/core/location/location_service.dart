import 'dart:async';

import 'package:flutter/services.dart';

import '../errors/app_failure.dart';
import '../errors/result.dart';
import '../platform/pigeon/location_api.g.dart' as pigeon;
import 'geo_point.dart';

export 'geo_point.dart';

/// What the UI needs to know about location access. Mirrors the native
/// states one-to-one, so each gets its own message and action.
enum LocationAccess {
  /// Never asked → show "Allow location" (triggers the system prompt).
  notDetermined,

  /// Said no → only Settings can change it ("Open Settings").
  denied,

  /// Parental controls / MDM → the user can't change it; no Settings button.
  restricted,

  /// Location Services off for the whole device.
  servicesDisabled,

  granted;

  bool get isGranted => this == granted;
}

/// The user's location, from our Swift Core Location module.
///
/// Screens depend on this interface, not on the Pigeon-generated classes:
/// tests pass a fake, and a change in the channel stays in this file.
abstract interface class LocationService {
  /// Current access, without prompting.
  Future<LocationAccess> access();

  /// Shows the system prompt if never asked; the answer once given.
  Future<LocationAccess> requestAccess();

  /// One fresh position. `PermissionFailure` / `LocationUnavailableFailure`.
  Future<Result<GeoPoint>> currentLocation();

  /// Opens this app's page in Settings (to re-enable a denied permission).
  Future<void> openSettings();

  /// Live positions while listened to. Cancelling the subscription stops
  /// Core Location (battery). Errors are [AppFailure]s.
  Stream<GeoPoint> watch();
}

class NativeLocationService implements LocationService {
  NativeLocationService({pigeon.LocationHostApi? api})
    : _api = api ?? pigeon.LocationHostApi();

  final pigeon.LocationHostApi _api;

  @override
  Future<LocationAccess> access() async =>
      _access(await _api.permissionStatus());

  @override
  Future<LocationAccess> requestAccess() async =>
      _access(await _api.requestPermission());

  /// Safety net: whatever happens natively, the caller (a spinner) gets an
  /// answer. A first fix normally takes 1–5 s.
  static const currentLocationTimeout = Duration(seconds: 15);

  @override
  Future<Result<GeoPoint>> currentLocation() async {
    try {
      final fix = await _api.currentLocation().timeout(currentLocationTimeout);
      return Ok(_point(fix));
    } on PlatformException catch (error) {
      return Err(_failure(error));
    } on TimeoutException {
      return const Err(LocationUnavailableFailure());
    }
  }

  @override
  Future<void> openSettings() => _api.openSettings();

  @override
  Stream<GeoPoint> watch() => pigeon
      .locationUpdates()
      .map(_point)
      // A native error arrives as a PlatformException on the stream; pass
      // it on as our own failure type.
      .handleError(
        (Object error) => throw _failure(error as PlatformException),
        test: (error) => error is PlatformException,
      );

  // ---------------------------------------------------------------------------

  static GeoPoint _point(pigeon.LocationFix fix) =>
      GeoPoint(fix.latitude, fix.longitude);

  static LocationAccess _access(pigeon.LocationPermission permission) =>
      switch (permission) {
        pigeon.LocationPermission.notDetermined => LocationAccess.notDetermined,
        pigeon.LocationPermission.denied => LocationAccess.denied,
        pigeon.LocationPermission.restricted => LocationAccess.restricted,
        pigeon.LocationPermission.servicesDisabled =>
          LocationAccess.servicesDisabled,
        pigeon.LocationPermission.authorized => LocationAccess.granted,
      };

  /// The typed codes the Swift side sends (NativeErrorCode.swift).
  static AppFailure _failure(PlatformException error) => switch (error.code) {
    'PERMISSION_DENIED' => const PermissionFailure(
      'Location permission is off. You can turn it on in Settings.',
    ),
    'PERMISSION_RESTRICTED' => const PermissionFailure(
      'Location access is restricted on this device.',
      isRestricted: true,
    ),
    'LOCATION_UNAVAILABLE' => const LocationUnavailableFailure(),
    _ => UnknownFailure(error.message ?? 'Location error (${error.code}).'),
  };
}
