import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/src/core/logging/app_logger.dart';

void main() {
  const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.dGhpcy1pcy1hLXNpZ25hdHVyZQ';

  group('AppLogger.redact', () {
    test('masks sensitive keys in nested maps and lists', () {
      final result = AppLogger.redact({
        'user': {'id': 7, 'email': 'a@b.com', 'name': 'Sam'},
        'access_token': jwt,
        'refreshToken': 'abc',
        'items': [
          {'password': 'hunter22'},
        ],
        'headers': {'Authorization': 'Bearer abc'},
      });

      expect(result, {
        'user': {'id': 7, 'email': '***', 'name': 'Sam'},
        'access_token': '***',
        'refreshToken': '***',
        'items': [
          {'password': '***'},
        ],
        'headers': {'Authorization': '***'},
      });
    });

    test('masks bearer tokens, JWTs and emails inside free text', () {
      expect(
        AppLogger.redactString('401 for Bearer abc.def-ghi and $jwt'),
        '401 for Bearer *** and ***',
      );
      expect(
        AppLogger.redactString('GET /users?email=sam.lee+1@mail.co.uk'),
        'GET /users?email=***',
      );
    });

    test('leaves harmless values untouched', () {
      expect(AppLogger.redact({'page': 2, 'ok': true}), {
        'page': 2,
        'ok': true,
      });
      expect(
        AppLogger.redactString('Loaded 20 services'),
        'Loaded 20 services',
      );
    });

    test('redacts objects via toString (e.g. exceptions)', () {
      expect(AppLogger.redact(Exception('token $jwt')), 'Exception: token ***');
    });
  });

  group('AppLogger output', () {
    test('redacts message, data and error before writing', () {
      final lines = <String>[];
      AppLogger(output: lines.add).error(
        'Login failed for sam@mail.com',
        data: {'password': 'secret123'},
        error: Exception('Bearer xyz'),
      );

      expect(lines.single, contains('[ERROR] Login failed for ***'));
      expect(lines.single, contains('{password: ***}'));
      expect(lines.single, contains('Bearer ***'));
      expect(lines.single, isNot(contains('secret123')));
    });

    test('drops messages below minLevel', () {
      final lines = <String>[];
      AppLogger(minLevel: LogLevel.warning, output: lines.add)
        ..debug('d')
        ..info('i')
        ..warning('w');

      expect(lines, ['[WARNING] w']);
    });
  });
}
