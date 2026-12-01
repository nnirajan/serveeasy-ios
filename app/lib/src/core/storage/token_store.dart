/// The access + refresh token pair returned by login / register / refresh.
final class AuthTokens {
  const AuthTokens({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;

  /// Never print token values, even by accident (`'$tokens'` in a log).
  @override
  String toString() => 'AuthTokens(***)';
}

/// Where the session's tokens are kept.
///
/// The network layer depends on this interface only. Step 5 adds the real
/// implementation backed by our Swift Keychain module; [InMemoryTokenStore]
/// is used until then, and in tests.
abstract interface class TokenStore {
  /// The saved tokens, or null when signed out.
  Future<AuthTokens?> read();

  Future<void> save(AuthTokens tokens);

  /// Called on logout and when a refresh fails.
  Future<void> clear();
}

/// Keeps tokens in memory only: lost when the app is killed.
/// TEMPORARY until the Keychain store (step 5); also handy as a test fake.
class InMemoryTokenStore implements TokenStore {
  AuthTokens? _tokens;

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> save(AuthTokens tokens) async => _tokens = tokens;

  @override
  Future<void> clear() async => _tokens = null;
}
