/// Build-time configuration, injected with
/// `--dart-define-from-file=env/<name>.json`.
///
/// Values are compile-time constants (`String.fromEnvironment`), so they can't
/// be changed at runtime and unused branches are tree-shaken. Switching from
/// the mock server to a real backend is just a different JSON file.
final class AppEnv {
  const AppEnv({
    required this.name,
    required this.apiBaseUrl,
    required this.wsUrl,
  });

  /// Reads the values passed via `--dart-define(-from-file)`.
  ///
  /// `String.fromEnvironment` must be called with `const`, so it can only be
  /// used here and not with a dynamic key.
  factory AppEnv.fromEnvironment() => AppEnv.parse(
    name: const String.fromEnvironment('ENV_NAME'),
    apiBaseUrl: const String.fromEnvironment('API_BASE_URL'),
    wsUrl: const String.fromEnvironment('WS_URL'),
  );

  /// Validates raw values and fails fast with an actionable message, so a
  /// misconfigured build crashes on launch rather than on the first request.
  factory AppEnv.parse({
    required String name,
    required String apiBaseUrl,
    required String wsUrl,
  }) {
    return AppEnv(
      name: name.isEmpty ? 'unknown' : name,
      apiBaseUrl: _parseUri('API_BASE_URL', apiBaseUrl, const {
        'http',
        'https',
      }),
      wsUrl: _parseUri('WS_URL', wsUrl, const {'ws', 'wss'}),
    );
  }

  /// e.g. `mock`, `prod`. Shown in debug UI and logs; never used for logic
  /// other than [isMock].
  final String name;
  final Uri apiBaseUrl;
  final Uri wsUrl;

  bool get isMock => name == 'mock';

  static Uri _parseUri(String key, String raw, Set<String> schemes) {
    if (raw.isEmpty) {
      throw StateError(
        'Missing $key. Run with --dart-define-from-file=env/mock.json '
        '(see README).',
      );
    }
    final uri = Uri.tryParse(raw);
    if (uri == null || !schemes.contains(uri.scheme) || uri.host.isEmpty) {
      throw StateError('$key must be an absolute ${schemes.join('/')} URL.');
    }
    return uri;
  }
}
