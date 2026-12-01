import 'package:material_ui/material_ui.dart';

import '../../../../core/validators/validators.dart';

/// Password input with a show/hide toggle. Owns only the "obscured" flag,
/// which is pure UI state, so it doesn't belong in a cubit.
class PasswordField extends StatefulWidget {
  const PasswordField({
    required this.controller,
    required this.autofillHint,
    this.enabled = true,
    this.serverError,
    this.helperText,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;

  /// `AutofillHints.password` on login; `AutofillHints.newPassword` on
  /// register, which makes iOS offer a strong generated password.
  final String autofillHint;
  final bool enabled;
  final String? serverError;

  /// Hint under the field (e.g. the password rule). Aligned with error
  /// messages, replaced by an error when there is one, and read by VoiceOver
  /// together with the field.
  final String? helperText;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _obscured,
      forceErrorText: widget.serverError,
      decoration: InputDecoration(
        labelText: 'Password',
        helperText: widget.helperText,
        suffixIcon: IconButton(
          // Semantic label for VoiceOver (brief: labels on icon buttons).
          tooltip: _obscured ? 'Show password' : 'Hide password',
          icon: Icon(
            _obscured
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscured = !_obscured),
        ),
      ),
      textInputAction: TextInputAction.done,
      autocorrect: false,
      autofillHints: [widget.autofillHint],
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      validator: Validators.password,
    );
  }
}
