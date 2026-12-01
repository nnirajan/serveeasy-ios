import 'dart:convert';

import 'package:flutter/services.dart';

import '../platform/pigeon/keychain_api.g.dart';
import 'token_store.dart';

/// Thrown when the native Keychain module fails (`KEYCHAIN_ERROR`).
/// The error mapper turns it into `StorageFailure`.
class KeychainException implements Exception {
  const KeychainException(this.code, [this.message]);

  final String code;
  final String? message;

  @override
  String toString() => 'KeychainException($code)';
}

/// [TokenStore] backed by our Swift Keychain module (via Pigeon).
///
/// - Both tokens are stored as ONE JSON item, so a save is a single atomic
///   Keychain write (never a new access token with an old refresh token).
/// - Keeps an in-memory copy: the auth interceptor reads the token on every
///   request, and a channel round trip each time would be wasteful.
class KeychainTokenStore implements TokenStore {
  KeychainTokenStore(this._api);

  final KeychainHostApi _api;

  static const _key = 'auth_tokens';

  AuthTokens? _cached;
  bool _loaded = false;

  @override
  Future<AuthTokens?> read() async {
    if (!_loaded) {
      final raw = await _guard(() => _api.read(_key));
      _cached = raw == null ? null : _decode(raw);
      _loaded = true;
    }
    return _cached;
  }

  @override
  Future<void> save(AuthTokens tokens) async {
    final json = jsonEncode({
      'access_token': tokens.accessToken,
      'refresh_token': tokens.refreshToken,
    });
    // Keychain first: if it fails, the in-memory copy stays unchanged.
    await _guard(() => _api.save(_key, json));
    _cached = tokens;
    _loaded = true;
  }

  @override
  Future<void> clear() async {
    // Forget in memory even if the Keychain delete fails, so this session is
    // signed out no matter what.
    _cached = null;
    _loaded = true;
    await _guard(() => _api.delete(_key));
  }

  /// Native errors arrive as `PlatformException`; expose them as our own type
  /// so no caller depends on Flutter's channel exception.
  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      throw KeychainException(e.code, e.message);
    }
  }

  /// A corrupt/old-format item is treated as "signed out", not a crash.
  AuthTokens? _decode(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, Object?>;
      return AuthTokens(
        accessToken: map['access_token']! as String,
        refreshToken: map['refresh_token']! as String,
      );
    } on Object {
      return null;
    }
  }
}
