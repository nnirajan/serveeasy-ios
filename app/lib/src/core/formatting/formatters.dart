import 'package:intl/intl.dart';

/// Display formatting, in one place. The domain keeps raw values (cents,
/// Duration, km); only the UI turns them into text.
abstract final class Formatters {
  /// Mock data is Australian (Sydney providers): AUD shown as "$45.50".
  static final _currency = NumberFormat.currency(locale: 'en_AU', symbol: r'$');

  /// 4550 → "$45.50". Division happens only here, for display.
  static String price(int cents) => _currency.format(cents / 100);

  /// 90 min → "1 h 30 min", 45 min → "45 min", 120 min → "2 h".
  static String duration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours == 0) return '$minutes min';
    if (minutes == 0) return '$hours h';
    return '$hours h $minutes min';
  }

  /// 0.82 → "820 m", 4.3 → "4.3 km".
  static String distance(double km) =>
      km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';
}
