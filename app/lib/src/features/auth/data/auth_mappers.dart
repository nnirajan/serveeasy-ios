import '../../../core/storage/token_store.dart';
import '../domain/entities/user.dart';

// JSON <-> domain for the auth API. The only place that knows the API's
// field names; a real backend with different names changes only this file.
//
// Parsing is strict (`!` + `as`): a malformed response throws here, and
// `runApiCall` turns it into a logged UnknownFailure instead of a crash.

User userFromJson(Map<String, Object?> json) => User(
  id: json['id']! as String,
  name: json['name']! as String,
  email: json['email']! as String,
);

Map<String, Object?> userToJson(User user) => {
  'id': user.id,
  'name': user.name,
  'email': user.email,
};

/// From the login / register / refresh response.
AuthTokens tokensFromJson(Map<String, Object?> json) => AuthTokens(
  accessToken: json['access_token']! as String,
  refreshToken: json['refresh_token']! as String,
);
