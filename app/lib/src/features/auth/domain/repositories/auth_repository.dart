import '../../../../core/errors/result.dart';
import '../entities/user.dart';

/// Everything the app needs to know about signing in and out.
///
/// Domain contract only (pure Dart): the presentation layer depends on this,
/// and the data layer implements it with Dio + the Keychain. Tests can swap
/// in a fake without any network or platform code.
abstract interface class AuthRepository {
  /// Restores the saved session on app start (splash screen).
  /// Returns the signed-in user, or null when there's no valid session.
  Future<User?> restoreSession();

  /// `POST /auth/login`. On success the tokens are already stored securely.
  Future<Result<User>> login({required String email, required String password});

  /// `POST /auth/register`. Signs the new user in on success.
  Future<Result<User>> register({
    required String name,
    required String email,
    required String password,
  });

  /// Signs out locally: clears tokens, the saved user and cached data.
  /// Never fails from the user's point of view.
  Future<void> logout();

  /// Emits when the server ends the session (refresh token rejected), so the
  /// app can return to the login screen.
  Stream<void> get sessionExpired;
}
