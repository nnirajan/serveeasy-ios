/// Reusable form validation rules, shared by every feature (auth forms,
/// booking notes, ...).
///
/// Each returns an error message, or null when valid — Flutter's
/// `TextFormField.validator` signature, so they plug straight into forms:
///
/// ```dart
/// TextFormField(validator: Validators.email)
/// TextFormField(validator: (v) => Validators.required(v, message: 'Enter your name.'))
/// ```
///
/// Client-side checks give instant feedback; the server validates again and
/// remains the authority (its 400 field errors are shown the same way).
abstract final class Validators {
  /// Brief: password at least 8 characters. Same rule as the server.
  static const minPasswordLength = 8;

  /// Deliberately simple: something@something.tld, no spaces. Full RFC 5322
  /// validation rejects real addresses more often than it helps.
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Not empty after trimming.
  static String? required(String? value, {required String message}) {
    if ((value ?? '').trim().isEmpty) return message;
    return null;
  }

  /// Rules are composed with `??`: the first rule that fails wins.
  static String? email(String? value) =>
      required(value, message: 'Enter your email.') ??
      (_emailPattern.hasMatch(value!.trim())
          ? null
          : 'Enter a valid email address.');

  /// Length is checked on the raw value (spaces can be part of a password);
  /// a password of only spaces counts as empty.
  static String? password(String? value) =>
      required(value, message: 'Enter your password.') ??
      (value!.length < minPasswordLength
          ? 'Password must be at least $minPasswordLength characters.'
          : null);

  /// Optional field with an upper bound (e.g. booking notes, max 500).
  static String? maxLength(String? value, int max) {
    if ((value ?? '').length > max) return 'Keep it under $max characters.';
    return null;
  }
}
