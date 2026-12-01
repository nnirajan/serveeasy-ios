import 'package:material_ui/material_ui.dart';

/// Light and dark Material 3 themes generated from one seed colour.
///
/// `ColorScheme.fromSeed` builds tonal palettes whose `on*` / container pairs
/// meet WCAG contrast in both brightnesses, so components get accessible
/// colours by default; we only override shape/size, never raw colours.
abstract final class AppTheme {
  static const _seed = Color(0xFF006A6A); // teal: "service / trust"

  /// Space around the floating label where it cuts the outline border
  /// (Material default). Also used to align helper/error text, see below.
  static const _labelGap = 4.0;

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: brightness,
    );
    const radius = BorderRadius.all(Radius.circular(12));
    // 48x48 is the minimum touch target (Material; Apple HIG says 44pt).
    const minTouch = Size(64, 48);

    return ThemeData(
      colorScheme: scheme,
      inputDecorationTheme: const InputDecorationThemeData(
        border: OutlineInputBorder(borderRadius: radius, gapPadding: _labelGap),
        // Helper/error text starts at the field's left edge (same column as
        // the title and the border) instead of Material's 16pt inset.
        // Flutter adds the border's gapPadding to this start value, so we
        // subtract it: -4 + 4 = 0. Top 4 keeps the default gap under the field.
        supportingTextPadding: EdgeInsetsDirectional.only(
          start: -_labelGap,
          top: 4,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: minTouch),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: minTouch),
      ),
      cardTheme: const CardThemeData(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    );
  }
}
