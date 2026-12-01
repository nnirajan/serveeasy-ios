import 'package:material_ui/material_ui.dart';

/// Primary form button that shows a spinner and is disabled while [loading],
/// so a request can't be sent twice.
class SubmitButton extends StatelessWidget {
  const SubmitButton({
    required this.label,
    required this.loadingLabel,
    required this.loading,
    required this.onPressed,
    super.key,
  });

  final String label;

  /// Read by VoiceOver while the spinner shows (e.g. "Logging in").
  final String loadingLabel;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: loadingLabel,
              ),
            )
          : Text(label),
    );
  }
}
