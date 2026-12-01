import 'dart:convert';
import 'dart:math';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'http_helpers.dart';
import 'mock_db.dart';

/// Register / login / refresh, and the access-token check used by every
/// protected endpoint.
class Auth {
  Auth(this._db, {this.accessTtl = const Duration(minutes: 15)});

  final MockDb _db;

  /// How long an access token is valid. Short on purpose so the app's
  /// refresh flow actually runs; override with ACCESS_TTL_SECONDS.
  final Duration accessTtl;

  /// access token -> who it belongs to and when it expires.
  final _accessTokens = <String, ({String userId, DateTime expiresAt})>{};

  /// refresh token -> user id. One-time use (rotated on every refresh).
  final _refreshTokens = <String, String>{};

  final _random = Random.secure();

  void addRoutes(Router router) {
    router
      ..post('/auth/register', _register)
      ..post('/auth/login', _login)
      ..post('/auth/refresh', _refresh)
      // Our extension (not in the brief's contract): revoke the session.
      ..post('/auth/logout', _logout)
      // Demo helper: make every access token invalid right now, so the next
      // app request gets a 401 and the refresh flow can be shown on video.
      ..post('/admin/expire-tokens', (Request _) {
        _accessTokens.clear();
        return jsonResponse({'expired': true});
      });
  }

  /// Answers 401 for every request without a valid access token, except the
  /// public paths (`/health`, `/auth/*`, `/admin/*`). Handlers behind it can
  /// rely on [userIdFor] returning a user.
  Middleware requireAuth() =>
      (Handler inner) => (Request request) {
        final path = '/${request.url.path}';
        final isPublic =
            path == '/health' ||
            path.startsWith('/auth/') ||
            path.startsWith('/admin/');
        if (isPublic || userIdFor(request) != null) return inner(request);
        return errorResponse(401, 'Access token expired or invalid.');
      };

  /// The user id behind the request's `Authorization: Bearer <token>`, or
  /// null if the header is missing, unknown, or expired (→ caller sends 401).
  String? userIdFor(Request request) {
    final header = request.headers['authorization'];
    if (header == null || !header.startsWith('Bearer ')) return null;

    final session = _accessTokens[header.substring('Bearer '.length)];
    if (session == null || DateTime.now().isAfter(session.expiresAt)) {
      return null;
    }
    return session.userId;
  }

  // ---------------------------------------------------------------------------
  // Handlers
  // ---------------------------------------------------------------------------

  Future<Response> _register(Request request) async {
    final body = await readJsonObject(request);
    if (body == null) return errorResponse(400, 'Body must be a JSON object.');

    final name = (body['name'] as String? ?? '').trim();
    final email = (body['email'] as String? ?? '').trim().toLowerCase();
    final password = body['password'] as String? ?? '';

    // Same rules as the app's form validation (brief: email format, >= 8).
    final errors = <String, String>{
      if (name.isEmpty) 'name': 'Name is required.',
      if (!_emailPattern.hasMatch(email)) 'email': 'Enter a valid email.',
      if (password.length < 8) 'password': 'At least 8 characters.',
    };
    if (errors.isNotEmpty) {
      return errorResponse(
        400,
        'Please fix the highlighted fields.',
        errors: errors,
      );
    }

    if (_db.users.any((u) => u['email'] == email)) {
      return errorResponse(
        409,
        'An account with this email already exists.',
        errors: {'email': 'Already registered.'},
      );
    }

    final user = {
      'id': _db.newId('usr'),
      'name': name,
      'email': email,
      'password': password,
    };
    _db.users.add(user);
    return jsonResponse(_issueTokens(user), status: 201);
  }

  Future<Response> _login(Request request) async {
    final body = await readJsonObject(request);
    if (body == null) return errorResponse(400, 'Body must be a JSON object.');

    final email = (body['email'] as String? ?? '').trim().toLowerCase();
    final password = body['password'] as String? ?? '';
    final user = _db.users
        .where((u) => u['email'] == email && u['password'] == password)
        .firstOrNull;

    // Same message for "no such email" and "wrong password", so the API
    // doesn't reveal which emails are registered.
    if (user == null) return errorResponse(401, 'Invalid email or password.');
    return jsonResponse(_issueTokens(user));
  }

  /// Revokes the refresh token from the body and the access token from the
  /// Authorization header (if any). Always 204, even for unknown tokens:
  /// logging out twice is fine, and the response reveals nothing.
  Future<Response> _logout(Request request) async {
    final body = await readJsonObject(request);
    final refreshToken = body?['refresh_token'];
    if (refreshToken is String) _refreshTokens.remove(refreshToken);

    final header = request.headers['authorization'];
    if (header != null && header.startsWith('Bearer ')) {
      _accessTokens.remove(header.substring('Bearer '.length));
    }
    return Response(204);
  }

  Future<Response> _refresh(Request request) async {
    final body = await readJsonObject(request);
    final token = body?['refresh_token'] as String?;

    // remove() = one-time use: the old refresh token dies here (rotation).
    final userId = token == null ? null : _refreshTokens.remove(token);
    final user = _db.users.where((u) => u['id'] == userId).firstOrNull;
    if (user == null) {
      return errorResponse(401, 'Session expired. Please log in again.');
    }
    return jsonResponse(_issueTokens(user));
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// New access + refresh pair, in the login response shape.
  Map<String, Object?> _issueTokens(Map<String, Object?> user) {
    final userId = user['id']! as String;
    final access = _newToken();
    final refresh = _newToken();
    _accessTokens[access] = (
      userId: userId,
      expiresAt: DateTime.now().add(accessTtl),
    );
    _refreshTokens[refresh] = userId;

    return {
      'access_token': access,
      'refresh_token': refresh,
      'token_type': 'Bearer',
      'expires_in': accessTtl.inSeconds,
      // Never send the password back.
      'user': {'id': userId, 'name': user['name'], 'email': user['email']},
    };
  }

  /// 32 cryptographically random bytes, URL-safe text. Opaque to the app.
  String _newToken() => base64Url
      .encode(List.generate(32, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
}
