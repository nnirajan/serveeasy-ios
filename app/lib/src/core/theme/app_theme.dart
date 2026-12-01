import 'package:material_ui/material_ui.dart';

/// Light and dark Material 3 themes generated from one seed colour.
///
/// `ColorScheme.fromSeed` builds tonal palettes whose `on*` / container pairs
/// meet WCAG contrast in both brightnesses, so components get accessible
/// colours by default; we only override shape/size, never raw colours.
abstract final class AppTheme {
  static const _seed = Color(0xFF006A6A); // teal: "service / trust"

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
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: radius),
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
