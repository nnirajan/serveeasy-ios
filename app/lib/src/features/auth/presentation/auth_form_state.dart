import 'package:equatable/equatable.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/presentation/load_status.dart';
import '../domain/entities/user.dart';

/// State of the login and register forms (same shape for both).
class AuthFormState extends Equatable {
  const AuthFormState({
    this.status = LoadStatus.initial,
    this.failure,
    this.user,
  });

  final LoadStatus status;

  /// Set when [status] is failure. ValidationFailure carries per-field
  /// messages from the server (shown under the fields).
  final AppFailure? failure;

  /// Set when [status] is success.
  final User? user;

  /// Server messages for individual fields (400 responses).
  Map<String, String> get fieldErrors => switch (failure) {
    ValidationFailure(:final fieldErrors) => fieldErrors,
    _ => const {},
  };

  /// A message for the whole form, unless the server explained per field.
  String? get formError =>
      failure != null && fieldErrors.isEmpty ? failure!.message : null;

  @override
  List<Object?> get props => [status, failure, user];
}
