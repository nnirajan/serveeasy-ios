/// Spacing scale (4-pt grid) so paddings stay consistent across screens.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;
}

/// Layout breakpoints in logical pixels.
abstract final class Breakpoints {
  /// At or above this width we show a navigation rail and list-detail split
  /// (every iPad in both orientations, including iPad mini portrait at 744;
  /// every iPhone stays below it in portrait).
  static const double split = 700;

  static bool isWide(double width) => width >= split;
}
