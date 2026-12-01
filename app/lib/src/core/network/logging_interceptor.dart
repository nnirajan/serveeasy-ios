import 'package:dio/dio.dart';

import '../logging/app_logger.dart';

/// One debug line per HTTP call: method, path, status, duration.
///
/// Never logs headers (Authorization) or bodies (tokens, personal data);
/// query parameters go through the logger's redaction.
///
/// Put it FIRST in the list: Dio runs interceptors in order, so it then sees
/// every 401 before [AuthInterceptor] handles it. Also added to the plain Dio
/// so the refresh and retry calls show up too.
class LoggingInterceptor extends Interceptor {
  LoggingInterceptor(this._logger);

  final AppLogger _logger;

  static const _stopwatchKey = 'log_stopwatch';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // Stopwatch, not DateTime: it's monotonic (unaffected by clock changes).
    options.extra[_stopwatchKey] = Stopwatch()..start();
    handler.next(options);
  }

  @override
  void onResponse(
    Response<Object?> response,
    ResponseInterceptorHandler handler,
  ) {
    _log(response.requestOptions, '${response.statusCode}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // No response = network-level failure: log its type (e.g. connectionError).
    _log(err.requestOptions, '${err.response?.statusCode ?? err.type.name}');
    handler.next(err);
  }

  void _log(RequestOptions options, String outcome) {
    final stopwatch = options.extra[_stopwatchKey];
    final ms = stopwatch is Stopwatch ? stopwatch.elapsedMilliseconds : '?';
    _logger.debug(
      'HTTP ${options.method} ${options.path} → $outcome (${ms}ms)',
      data: options.queryParameters.isEmpty ? null : options.queryParameters,
    );
  }
}
