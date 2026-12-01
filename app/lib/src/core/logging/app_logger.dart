import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

/// The only way app code logs. Never call `print`/`debugPrint` directly.
///
/// Everything passed in — message, structured [data], and errors — goes
/// through [redact] first, so tokens, passwords and emails can't reach the
/// console or device logs even if a caller logs a whole request/response map.
///
/// Release builds only emit [LogLevel.warning] and above. A crash reporter
/// (Crashlytics/Sentry) would be added here as another sink.
class AppLogger {
  AppLogger({LogLevel? minLevel, void Function(String line)? output})
    : minLevel = minLevel ?? (kReleaseMode ? LogLevel.warning : LogLevel.debug),
      _output = output ?? debugPrint;

  final LogLevel minLevel;

  /// Injectable so tests can capture output. `debugPrint` throttles long
  /// output, so lines are not dropped by the iOS log.
  final void Function(String line) _output;

  static const redacted = '***';

  void debug(String message, {Object? data}) =>
      _log(LogLevel.debug, message, data: data);

  void info(String message, {Object? data}) =>
      _log(LogLevel.info, message, data: data);

  void warning(String message, {Object? data, Object? error}) =>
      _log(LogLevel.warning, message, data: data, error: error);

  void error(
    String message, {
    Object? data,
    Object? error,
    StackTrace? stackTrace,
  }) => _log(
    LogLevel.error,
    message,
    data: data,
    error: error,
    stackTrace: stackTrace,
  );

  void _log(
    LogLevel level,
    String message, {
    Object? data,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (level.index < minLevel.index) return;

    final buffer = StringBuffer('[${level.name.toUpperCase()}] ')
      ..write(redactString(message));
    if (data != null) buffer.write(' | data=${redact(data)}');
    if (error != null) buffer.write(' | error=${redact(error)}');
    _output(buffer.toString());
    if (stackTrace != null) _output(stackTrace.toString());
  }

  // ---------------------------------------------------------------------------
  // Redaction (public + static so it can be unit-tested and reused, e.g. by
  // the Dio logging interceptor).
  // ---------------------------------------------------------------------------

  /// Exact keys (normalised: lower-case, no `_`/`-`) that are always secret.
  static const _sensitiveKeys = {
    'authorization',
    'cookie',
    'setcookie',
    'email',
    'phone',
  };

  /// Any key containing one of these is secret: `access_token`,
  /// `refreshToken`, `device_token`, `new_password`, ...
  static const _sensitiveKeyParts = {'token', 'password', 'secret'};

  static bool isSensitiveKey(Object? key) {
    final normalised = key.toString().toLowerCase().replaceAll(
      RegExp('[_-]'),
      '',
    );
    return _sensitiveKeys.contains(normalised) ||
        _sensitiveKeyParts.any(normalised.contains);
  }

  /// Recursively masks sensitive map values and sensitive patterns in strings.
  static Object? redact(Object? value) {
    return switch (value) {
      null => null,
      String() => redactString(value),
      Map<Object?, Object?>() => {
        for (final entry in value.entries)
          entry.key: isSensitiveKey(entry.key) ? redacted : redact(entry.value),
      },
      Iterable<Object?>() => [for (final item in value) redact(item)],
      num() || bool() => value,
      // Exceptions etc.: their toString may embed URLs or bodies.
      _ => redactString(value.toString()),
    };
  }

  // `Bearer <token>` in headers or error strings.
  static final _bearer = RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*');
  // A JWT anywhere: three base64url segments, header always starts `eyJ`.
  static final _jwt = RegExp(r'eyJ[\w-]*\.[\w-]+\.[\w-]+');
  static final _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');

  static String redactString(String input) => input
      .replaceAll(_bearer, 'Bearer $redacted')
      .replaceAll(_jwt, redacted)
      .replaceAll(_email, redacted);
}
