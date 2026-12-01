import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/src/core/env/app_env.dart';

void main() {
  group('AppEnv.parse', () {
    test('parses a valid mock config', () {
      final env = AppEnv.parse(
        name: 'mock',
        apiBaseUrl: 'http://localhost:8080',
        wsUrl: 'ws://localhost:8080/ws/bookings',
      );

      expect(env.isMock, isTrue);
      expect(env.apiBaseUrl, Uri.parse('http://localhost:8080'));
      expect(env.wsUrl.path, '/ws/bookings');
    });

    test('fails fast with a hint when a value is missing', () {
      expect(
        () => AppEnv.parse(name: 'mock', apiBaseUrl: '', wsUrl: 'ws://x'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('--dart-define-from-file'),
          ),
        ),
      );
    });

    test('rejects a wrong scheme', () {
      expect(
        () => AppEnv.parse(
          name: 'prod',
          apiBaseUrl: 'https://api.example.com',
          wsUrl: 'https://api.example.com/ws',
        ),
        throwsStateError,
      );
    });
  });
}
