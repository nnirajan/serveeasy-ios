// Pigeon definition for the native Keychain module.
//
// This file is NOT compiled into the app. It's the single source of truth
// from which Pigeon generates both sides of the platform channel:
//   - Dart:  lib/src/core/platform/pigeon/keychain_api.g.dart (class to call)
//   - Swift: ios/Runner/Pigeon/KeychainApi.g.swift (protocol to implement)
//
// Regenerate after editing (from app/):
//   fvm dart run pigeon --input pigeons/keychain_api.dart
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/core/platform/pigeon/keychain_api.g.dart',
    swiftOut: 'ios/Runner/Pigeon/KeychainApi.g.swift',
    dartPackageName: 'serveeasy',
  ),
)
/// Generic secure key/value storage backed by the iOS Keychain
/// (`kSecClassGenericPassword`).
///
/// Errors arrive in Dart as `PlatformException` with code `KEYCHAIN_ERROR`.
/// A missing item is NOT an error: [read] returns null and [delete] is a
/// no-op, so callers don't need to special-case "nothing saved yet".
@HostApi()
abstract class KeychainHostApi {
  /// Inserts or replaces the value for [key].
  @async
  void save(String key, String value);

  /// The value for [key], or null if nothing is stored.
  @async
  String? read(String key);

  /// Removes [key] (no error if it doesn't exist).
  @async
  void delete(String key);

  /// Removes every item this app stored (used by the reinstall wipe).
  @async
  void deleteAll();
}
