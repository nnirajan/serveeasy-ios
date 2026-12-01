import 'package:dio/dio.dart';

import '../connectivity/connectivity_cubit.dart';

/// Tells [ConnectivityCubit] whether our requests reach the server.
///
/// - Any HTTP response (even 404/500) → the server is reachable → online.
/// - Connection error / timeout with no response → offline.
///
/// Observes only: always passes the request/response/error on unchanged.
class ConnectivityInterceptor extends Interceptor {
  ConnectivityInterceptor(this._connectivity);

  final ConnectivityCubit _connectivity;

  @override
  void onResponse(
    Response<Object?> response,
    ResponseInterceptorHandler handler,
  ) {
    _connectivity.reportRequestSucceeded();
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response != null) {
      // The server answered with an error status: still reachable.
      _connectivity.reportRequestSucceeded();
    } else if (_isUnreachable(err.type)) {
      _connectivity.reportRequestFailed();
    }
    handler.next(err);
  }

  static bool _isUnreachable(DioExceptionType type) => switch (type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => true,
    // Cancelled, bad certificate, parsing, ... say nothing about reachability.
    _ => false,
  };
}
