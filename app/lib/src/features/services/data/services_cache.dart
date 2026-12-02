import 'dart:convert';

import 'package:hive_ce/hive_ce.dart';

import '../../../core/storage/clearable_cache.dart';

/// One cached API page: the raw JSON items as the API returned them.
typedef CachedServicesPage = ({
  List<Object?> items,
  bool hasMore,
  DateTime savedAt,
});

/// Local copy of service data for offline use (brief §3.4).
///
/// Stores the API's raw JSON (as strings) in a Hive box, so the same mapper
/// (`servicesFromJson`) reads cache and network alike — no Hive adapters or
/// code generation. Keys:
/// - `page:<query>`  → one list page for that exact query (search/filters)
/// - `service:<id>`  → one service, so detail works offline
class ServicesCache implements ClearableCache {
  ServicesCache(this._box);

  static const boxName = 'services_cache';

  final Box<String> _box;

  Future<void> savePage(
    String queryKey, {
    required List<Object?> items,
    required bool hasMore,
  }) async {
    await _box.putAll({
      'page:$queryKey': jsonEncode({
        'items': items,
        'has_more': hasMore,
        'saved_at': DateTime.now().toUtc().toIso8601String(),
      }),
      // Each service by id too: opening any listed service works offline.
      for (final item in items.cast<Map<String, Object?>>())
        'service:${item['id']}': jsonEncode(item),
    });
  }

  /// The cached page, or null if never saved (or unreadable).
  CachedServicesPage? readPage(String queryKey) {
    final map = _decode(_box.get('page:$queryKey'));
    if (map == null) return null;
    return (
      items: map['items']! as List<Object?>,
      hasMore: map['has_more']! as bool,
      savedAt: DateTime.parse(map['saved_at']! as String),
    );
  }

  Future<void> saveService(Map<String, Object?> json) =>
      _box.put('service:${json['id']}', jsonEncode(json));

  Map<String, Object?>? readService(String id) =>
      _decode(_box.get('service:$id'));

  /// Logout: remove everything.
  @override
  Future<void> clear() => _box.clear();

  /// A corrupt entry (e.g. from an older app version) counts as "not cached"
  /// rather than crashing the screen.
  static Map<String, Object?>? _decode(String? raw) {
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, Object?>;
    } on Object {
      return null;
    }
  }
}
