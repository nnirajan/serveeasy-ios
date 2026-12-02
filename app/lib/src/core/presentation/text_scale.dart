import 'package:flutter/widgets.dart';

/// Dynamic Type helpers.
extension TextScaleX on BuildContext {
  /// The iOS *accessibility* text sizes (Settings › Accessibility › Larger
  /// Text) start around 1.5×. From there, side-by-side layouts leave text a
  /// few letters wide, so widgets stack vertically instead (HIG: "Larger
  /// text sizes"). Rebuilds when the user changes the setting.
  bool get usesLargeText => MediaQuery.textScalerOf(this).scale(1) >= 1.5;
}
