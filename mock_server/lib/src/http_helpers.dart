import 'dart:convert';

import 'package:shelf/shelf.dart';

/// JSON response with the right content type.
Response jsonResponse(Object? body, {int status = 200}) => Response(
  status,
  body: jsonEncode(body),
  headers: {'content-type': 'application/json'},
);

/// Every error uses one shape, so the app can map it in one place:
/// `{"message": "...", "errors": {"email": "Already registered"}}`.
Response errorResponse(
  int status,
  String message, {
  Map<String, String>? errors,
}) => jsonResponse({
  'message': message,
  if (errors != null && errors.isNotEmpty) 'errors': errors,
}, status: status);

/// Parses the request body as a JSON object, or returns null if it isn't one
/// (the caller then answers 400).
Future<Map<String, Object?>?> readJsonObject(Request request) async {
  try {
    final decoded = jsonDecode(await request.readAsString());
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}
