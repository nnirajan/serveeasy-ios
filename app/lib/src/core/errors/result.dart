import 'app_failure.dart';

/// Outcome of an operation that can fail in an expected way.
///
/// Repositories return `Result<T>` instead of throwing, so callers handle
/// failure explicitly with an exhaustive switch:
///
/// ```dart
/// switch (await repo.login(email, password)) {
///   case Ok(:final value): emit(LoggedIn(value));
///   case Err(:final failure): emit(LoginError(failure));
/// }
/// ```
///
/// Named `Ok`/`Err` (not `Success`/`Failure`) to avoid clashing with
/// [AppFailure] and Dart's own `Error` type.
sealed class Result<T> {
  const Result();

  const factory Result.ok(T value) = Ok<T>;
  const factory Result.err(AppFailure failure) = Err<T>;

  /// Collapses both cases into one value; handy in UI and tests.
  R fold<R>(R Function(T value) onOk, R Function(AppFailure failure) onErr) {
    return switch (this) {
      Ok(:final value) => onOk(value),
      Err(:final failure) => onErr(failure),
    };
  }
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);

  final T value;

  @override
  String toString() => 'Ok($value)';
}

final class Err<T> extends Result<T> {
  const Err(this.failure);

  final AppFailure failure;

  @override
  String toString() => 'Err(${failure.runtimeType})';
}
