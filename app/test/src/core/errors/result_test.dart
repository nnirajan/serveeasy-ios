import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/src/core/errors/app_failure.dart';
import 'package:serveeasy/src/core/errors/result.dart';

void main() {
  test('fold picks the matching branch', () {
    const Result<int> ok = Result.ok(2);
    const Result<int> err = Result.err(NotFoundFailure());

    expect(ok.fold((v) => 'ok $v', (f) => 'err'), 'ok 2');
    expect(err.fold((v) => 'ok', (f) => f.message), 'Not found.');
  });

  test('failures compare by value (needed for bloc state equality)', () {
    expect(
      const ConflictFailure('Slot taken'),
      const ConflictFailure('Slot taken'),
    );
    expect(
      const ServerFailure(statusCode: 500),
      isNot(const ServerFailure(statusCode: 503)),
    );
  });
}
