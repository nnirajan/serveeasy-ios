import 'dart:async';

import 'package:dio/dio.dart';

import '../logging/app_logger.dart';
import '../storage/token_store.dart';

/// Adds the access token to requests and recovers from expired tokens.
///
/// - **onRequest**: `Authorization: Bearer <access token>` on every
///   protected request (not on `/auth/*`).
/// - **onError 401**: refresh the tokens ONCE, then retry the request.
///   Extends [QueuedInterceptor], so concurrent 401s are handled one at a
///   time: the first refreshes, the rest see the new token and just retry.
/// - **Refresh rejected** (server says the session is over): clear tokens and
///   emit on [sessionExpired] → the app logs out and shows login.
///
/// Every path calls the handler exactly once — a missed call hangs the
/// request forever, a double call throws.
class AuthInterceptor extends QueuedInterceptor {
  // `this._x` named params: callers still write `tokenStore:` (Dart 3.11+).
  AuthInterceptor({
    required this._tokenStore,
    required this._plainDio,
    required this._logger,
  });

  final TokenStore _tokenStore;

  /// A Dio WITHOUT this interceptor, used for `/auth/refresh` and the retry.
  /// Using the main Dio here would queue the retry behind the error being
  /// handled right now → deadlock.
  final Dio _plainDio;

  final AppLogger _logger;

  final _sessionExpired = StreamController<void>.broadcast();

  /// Fires when the session can't be recovered. The session cubit listens
  /// and logs the user out (step 6).
  Stream<void> get sessionExpired => _sessionExpired.stream;

  static const _retriedKey = 'auth_retried';

  /// Login/register/refresh don't carry a token, and their 401 means
  /// "wrong credentials", not "token expired" — never refresh for them.
  bool _isAuthEndpoint(RequestOptions options) =>
      options.path.startsWith('/auth/');

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      if (!_isAuthEndpoint(options)) {
        final tokens = await _tokenStore.read();
        if (tokens != null) {
          options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
        }
      }
      handler.next(options);
    } on Object catch (error, stackTrace) {
      // e.g. Keychain read failed: fail this request instead of hanging it.
      handler.reject(
        DioException(
          requestOptions: options,
          error: error,
          stackTrace: stackTrace,
        ),
      );
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    // `response` is null for network errors (no `!` here).
    final isExpiredToken =
        err.response?.statusCode == 401 &&
        !_isAuthEndpoint(options) &&
        options.extra[_retriedKey] != true; // retry at most once

    if (!isExpiredToken) {
      handler.next(err); // 403, 404, 500, timeouts... go to the error mapper
      return;
    }

    try {
      final current = await _tokenStore.read();
      if (current == null) {
        handler.next(err); // not signed in; nothing to refresh
        return;
      }

      // If another queued 401 already refreshed while this one waited, the
      // stored token differs from the one this request was sent with.
      final sentWith = options.headers['Authorization'];
      final alreadyRefreshed = sentWith != 'Bearer ${current.accessToken}';
      final tokens = alreadyRefreshed
          ? current
          : await _refresh(current.refreshToken);

      if (tokens == null) {
        await _tokenStore.clear();
        _logger.info('Session expired; refresh rejected');
        _sessionExpired.add(null);
        handler.next(err);
        return;
      }

      options
        ..headers['Authorization'] = 'Bearer ${tokens.accessToken}'
        ..extra[_retriedKey] = true;
      handler.resolve(await _plainDio.fetch<Object?>(options));
    } on DioException catch (retryError) {
      // Network failure during refresh/retry: keep the session (don't log
      // the user out for being offline) and report this error instead.
      handler.next(retryError);
    } on Object catch (error, stackTrace) {
      _logger.error(
        'Token refresh failed',
        error: error,
        stackTrace: stackTrace,
      );
      handler.next(err);
    }
  }

  /// New tokens, or null if the server rejected the refresh token
  /// (400/401 = session really over). Network/5xx errors are rethrown so the
  /// caller keeps the session.
  Future<AuthTokens?> _refresh(String refreshToken) async {
    try {
      final response = await _plainDio.post<Map<String, Object?>>(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = response.data ?? const {};
      final tokens = AuthTokens(
        accessToken: data['access_token']! as String,
        refreshToken: data['refresh_token']! as String,
      );
      await _tokenStore.save(tokens); // save BOTH: the refresh token rotated
      return tokens;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 400 || status == 401) return null;
      rethrow;
    }
  }

  Future<void> dispose() => _sessionExpired.close();
}
