import 'package:equatable/equatable.dart';

/// Every error the presentation layer is allowed to see.
///
/// The data layer maps transport/platform errors (DioException,
/// PlatformException, Hive errors) into one of these. Because the class is
/// `sealed`, a `switch` over an [AppFailure] must handle every subtype — adding
/// a new failure type makes the compiler point at every place that needs it.
///
/// [message] is always safe to show to a user: it never contains a raw server
/// body, a token, or personal data.
sealed class AppFailure extends Equatable {
  const AppFailure(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

/// No connection, DNS failure, connection refused, or timeout.
final class NetworkFailure extends AppFailure {
  const NetworkFailure([
    super.message = 'No internet connection. Check your network and retry.',
  ]);
}

/// 401 after the refresh-token attempt also failed: the session is over and
/// the user must log in again.
final class UnauthorizedFailure extends AppFailure {
  const UnauthorizedFailure([
    super.message = 'Your session has expired. Please log in again.',
  ]);
}

/// 403: authenticated, but not allowed. Deliberately NOT treated as a logout.
final class ForbiddenFailure extends AppFailure {
  const ForbiddenFailure([
    super.message = "You don't have permission to do that.",
  ]);
}

/// 400/422: the request was rejected. [fieldErrors] maps a field name
/// (e.g. `email`) to a message so forms can show it inline.
final class ValidationFailure extends AppFailure {
  const ValidationFailure(super.message, {this.fieldErrors = const {}});

  final Map<String, String> fieldErrors;

  @override
  List<Object?> get props => [message, fieldErrors];
}

/// 404.
final class NotFoundFailure extends AppFailure {
  const NotFoundFailure([super.message = 'Not found.']);
}

/// 409: e.g. the booking slot was taken by someone else in the meantime.
final class ConflictFailure extends AppFailure {
  const ConflictFailure(super.message);
}

/// 5xx.
final class ServerFailure extends AppFailure {
  const ServerFailure({
    this.statusCode,
    String message = 'Something went wrong on our side. Please retry.',
  }) : super(message);

  final int? statusCode;

  @override
  List<Object?> get props => [message, statusCode];
}

/// Native `PERMISSION_DENIED` / `PERMISSION_RESTRICTED`.
///
/// [isRestricted] = parental controls / MDM: the user cannot grant it, so the
/// UI should not offer "Open Settings".
final class PermissionFailure extends AppFailure {
  const PermissionFailure(super.message, {this.isRestricted = false});

  final bool isRestricted;

  @override
  List<Object?> get props => [message, isRestricted];
}

/// Native `LOCATION_UNAVAILABLE` (e.g. location services off, no fix).
final class LocationUnavailableFailure extends AppFailure {
  const LocationUnavailableFailure([
    super.message = 'Your location is unavailable right now.',
  ]);
}

/// Local persistence failed: Keychain (`KEYCHAIN_ERROR`) or the Hive cache.
final class StorageFailure extends AppFailure {
  const StorageFailure([
    super.message = "Couldn't access secure storage on this device.",
  ]);
}

/// Anything we did not anticipate. Logged with its stack trace at the
/// mapping site; the user only sees a generic message.
final class UnknownFailure extends AppFailure {
  const UnknownFailure([
    super.message = 'Something unexpected happened. Please retry.',
  ]);
}
