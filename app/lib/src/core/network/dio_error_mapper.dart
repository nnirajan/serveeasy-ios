import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../errors/app_failure.dart';
import '../errors/result.dart';
import '../logging/app_logger.dart';
import '../storage/keychain_token_store.dart';

/// Runs an API call and converts any error into a [Result], so repositories
/// never throw and the UI never sees a [DioException]:
///
/// ```dart
/// Future<Result<Service>> getService(String id) => runApiCall(
///   () async => serviceFromJson((await _dio.get('/services/$id')).data),
///   logger: _logger,
/// );
/// ```
Future<Result<T>> runApiCall<T>(
  Future<T> Function() call, {
  required AppLogger logger,
}) async {
  try {
    return Ok(await call());
  } on DioException catch (error) {
    final failure = mapDioError(error);
    if (failure is ServerFailure || failure is UnknownFailure) {
      logger.warning(
        'API ${error.requestOptions.method} '
        '${error.requestOptions.path} failed',
        error: '${error.type} ${error.response?.statusCode}',
      );
    }
    return Err(failure);
  } on KeychainException catch (error) {
    // e.g. login succeeded but saving the tokens to the Keychain failed.
    logger.warning('Secure storage failed during API call', error: error);
    return const Err(StorageFailure());
  } on PlatformException catch (error) {
    // Native call made directly through Pigeon (e.g. saving the user).
    logger.warning('Native call failed during API call', error: error.code);
    return Err(
      error.code == 'KEYCHAIN_ERROR'
          ? const StorageFailure()
          : const UnknownFailure(),
    );
  } on Object catch (error, stackTrace) {
    // Almost always a parsing bug: the JSON didn't have the expected shape.
    logger.error(
      'Unexpected error handling API response',
      error: error,
      stackTrace: stackTrace,
    );
    return const Err(UnknownFailure());
  }
}

/// Maps a [DioException] to the [AppFailure] the UI can handle.
AppFailure mapDioError(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
    case DioExceptionType.connectionError:
      return const NetworkFailure();
    case DioExceptionType.badCertificate:
      return const NetworkFailure("Couldn't establish a secure connection.");
    case DioExceptionType.cancel:
      return const UnknownFailure('The request was cancelled.');
    case DioExceptionType.unknown:
      // e.g. the auth interceptor couldn't read the token from the Keychain.
      return error.error is KeychainException
          ? const StorageFailure()
          : const UnknownFailure();
    case DioExceptionType.badResponse:
      // badResponse always has a response; still no `!`, just a fallback.
      return _fromResponse(error.response);
  }
}

AppFailure _fromResponse(Response<Object?>? response) {
  final status = response?.statusCode;
  final body = _ErrorBody.parse(response?.data);

  return switch (status) {
    400 || 422 => ValidationFailure(
      body.message ?? 'Please check the highlighted fields.',
      fieldErrors: body.fieldErrors,
    ),
    // On /auth/* a 401 means "wrong credentials": show the server's message
    // ("Invalid email or password."). Elsewhere it means the session ended.
    401 when _isAuthEndpoint(response) && body.message != null =>
      UnauthorizedFailure(body.message!),
    401 => const UnauthorizedFailure(),
    403 => const ForbiddenFailure(),
    404 => NotFoundFailure(body.message ?? 'Not found.'),
    409 => ConflictFailure(
      body.message ?? 'This was changed by someone else. Please refresh.',
    ),
    // Never show raw 5xx messages: they can contain internal details.
    final int code when code >= 500 => ServerFailure(statusCode: code),
    _ => const UnknownFailure(),
  };
}

bool _isAuthEndpoint(Response<Object?>? response) =>
    response?.requestOptions.path.startsWith('/auth/') ?? false;

/// Our API's error shape: `{"message": "...", "errors": {"email": "..."}}`.
/// Parsed defensively — a real backend or proxy may return HTML or nothing.
final class _ErrorBody {
  const _ErrorBody({this.message, this.fieldErrors = const {}});

  factory _ErrorBody.parse(Object? data) {
    if (data is! Map<String, Object?>) return const _ErrorBody();
    final message = data['message'];
    final errors = data['errors'];
    return _ErrorBody(
      message: message is String && message.isNotEmpty ? message : null,
      fieldErrors: {
        if (errors is Map<String, Object?>)
          for (final MapEntry(:key, :value) in errors.entries)
            if (value is String) key: value,
      },
    );
  }

  final String? message;
  final Map<String, String> fieldErrors;
}
