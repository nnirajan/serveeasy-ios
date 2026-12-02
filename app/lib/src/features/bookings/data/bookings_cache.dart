import 'dart:convert';

import 'package:hive_ce/hive_ce.dart';

import '../../../core/storage/clearable_cache.dart';

/// One cached page of a tab: the raw JSON items as the API returned them.
typedef CachedBookingsPage = ({
  List<Object?> items,
  bool hasMore,
  DateTime savedAt,
});

/// Local copy of the user's bookings for offline use (brief §3.4).
///
/// Same design as `ServicesCache`: raw API JSON stored as strings, read back
/// through the same mapper as the network. Not encrypted (DECISIONS #50);
/// wiped on logout / session expiry via [ClearableCache]. Keys:
/// - `page:<tab>:<page>` → one page of a tab (`page:upcoming:1`)
/// - `booking:<id>`      → one booking, so detail works offline
class BookingsCache implements ClearableCache {
  BookingsCache(this._box);

  static const boxName = 'bookings_cache';

  final Box<String> _box;

  Future<void> savePage(
    String tab,
    int page, {
    required List<Object?> items,
    required bool hasMore,
  }) async {
    await _box.putAll({
      'page:$tab:$page': jsonEncode({
        'items': items,
        'has_more': hasMore,
        'saved_at': DateTime.now().toUtc().toIso8601String(),
      }),
      for (final item in items.cast<Map<String, Object?>>())
        'booking:${item['id']}': jsonEncode(item),
    });
  }

  /// The cached page, or null if never saved (or unreadable).
  CachedBookingsPage? readPage(String tab, int page) {
    final map = _decode(_box.get('page:$tab:$page'));
    if (map == null) return null;
    return (
      items: map['items']! as List<Object?>,
      hasMore: map['has_more']! as bool,
      savedAt: DateTime.parse(map['saved_at']! as String),
    );
  }

  /// After detail / create / cancel, so the newest copy is what's offline.
  ///
  /// Note: the tab pages keep their old copy of this booking until the next
  /// successful list fetch — the list refetches whenever it's shown online.
  Future<void> saveBooking(Map<String, Object?> json) =>
      _box.put('booking:${json['id']}', jsonEncode(json));

  Map<String, Object?>? readBooking(String id) =>
      _decode(_box.get('booking:$id'));

  /// Logout / session expiry: remove everything.
  @override
  Future<void> clear() => _box.clear();

  /// A corrupt entry counts as "not cached" rather than crashing the screen.
  static Map<String, Object?>? _decode(String? raw) {
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, Object?>;
    } on Object {
      return null;
    }
  }
}
