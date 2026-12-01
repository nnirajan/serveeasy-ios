import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/errors/result.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../../../core/platform/pigeon/keychain_api.g.dart';
import '../../../core/storage/token_store.dart';
import '../domain/entities/user.dart';
import '../domain/repositories/auth_repository.dart';
import 'auth_mappers.dart';

/// [AuthRepository] backed by the REST API and the Keychain.
///
/// The signed-in user is saved next to the tokens (Keychain item
/// `session_user`): there's no `/auth/me` endpoint, and the email is personal
/// data, so it belongs in secure storage.
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required this._dio,
    required this._tokenStore,
    required this._keychain,
    required this._logger,
    required this._sessionExpired,
  });

  final Dio _dio;
  final TokenStore _tokenStore;
  final KeychainHostApi _keychain;
  final AppLogger _logger;
  final Stream<void> _sessionExpired;

  static const _userKey = 'session_user';

  @override
  Stream<void> get sessionExpired => _sessionExpired;

  @override
  Future<Result<User>> login({
    required String email,
    required String password,
  }) => _authenticate('/auth/login', {
    'email': email.trim(),
    'password': password,
  });

  @override
  Future<Result<User>> register({
    required String name,
    required String email,
    required String password,
  }) => _authenticate('/auth/register', {
    'name': name.trim(),
    'email': email.trim(),
    'password': password,
  });

  /// Login and register return the same shape: tokens + user.
  Future<Result<User>> _authenticate(String path, Map<String, Object?> body) {
    return runApiCall(() async {
      final response = await _dio.post<Map<String, Object?>>(path, data: body);
      final json = response.data ?? const {};
      final tokens = tokensFromJson(json);
      final user = userFromJson(json['user']! as Map<String, Object?>);

      await _tokenStore.save(tokens);
      await _keychain.save(_userKey, jsonEncode(userToJson(user)));
      _logger.info('Signed in');
      return user;
    }, logger: _logger);
  }

  /// Offline-first: a saved session is trusted without a network call. If the
  /// token has expired, the first request refreshes it — or, if the server
  /// rejects the refresh, [sessionExpired] fires and the user goes to login.
  @override
  Future<User?> restoreSession() async {
    try {
      if (await _tokenStore.read() == null) return null;

      final raw = await _keychain.read(_userKey);
      if (raw != null) {
        return userFromJson(jsonDecode(raw) as Map<String, Object?>);
      }
      // Tokens without a user (shouldn't happen): start clean.
      await logout();
      return null;
    } on Object catch (error) {
      // Keychain unavailable or corrupt data: treat as signed out.
      _logger.warning('Could not restore session', error: error);
      return null;
    }
  }

  @override
  Future<void> logout() async {
    // Each step on its own: one failing must not skip the others.
    // (Step 7 also clears the Hive cache here.)
    try {
      await _tokenStore.clear();
    } on Object catch (error) {
      _logger.warning('Logout: clearing tokens failed', error: error);
    }
    try {
      await _keychain.delete(_userKey);
    } on Object catch (error) {
      _logger.warning('Logout: clearing user failed', error: error);
    }
    _logger.info('Signed out');
  }
}
