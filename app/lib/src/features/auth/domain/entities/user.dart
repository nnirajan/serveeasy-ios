import 'package:equatable/equatable.dart';

/// The signed-in customer.
///
/// Immutable value type: two `User`s with the same fields are equal, so a
/// cubit re-emitting an identical user doesn't trigger a rebuild.
final class User extends Equatable {
  const User({required this.id, required this.name, required this.email});

  final String id;
  final String name;
  final String email;

  @override
  List<Object?> get props => [id, name, email];
}
