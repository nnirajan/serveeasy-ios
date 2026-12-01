import 'package:dio/dio.dart';

import '../env/app_env.dart';

/// Builds the app's single configured [Dio] (HTTP client).
///
/// Interceptors run in list order for requests, responses AND errors, so the
/// app passes `[logging, auth]`: logging sees every call (including a 401)
/// before auth handles it.
Dio buildDio(AppEnv env, {List<Interceptor> interceptors = const []}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: env.apiBaseUrl.toString(),
      // Fail fast on a dead network instead of a 60–120 s spinner; the
      // repository maps the timeout to NetworkFailure and the UI offers retry.
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      headers: const {'Accept': 'application/json'},
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
      // Default rule, kept explicit: only 2xx counts as success; anything
      // else becomes a DioException that the error mapper turns into an
      // AppFailure. (Note `&&` — `>= 200 || < 300` would accept everything.)
      validateStatus: (status) =>
          status != null && status >= 200 && status < 300,
    ),
  );
  dio.interceptors.addAll(interceptors);
  return dio;
}
