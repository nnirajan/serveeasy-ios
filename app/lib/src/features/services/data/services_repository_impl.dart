import 'package:dio/dio.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/dio_error_mapper.dart';
import '../domain/entities/service.dart';
import '../domain/repositories/services_repository.dart';
import 'service_mappers.dart';
import 'services_cache.dart';

/// [ServicesRepository] backed by the REST API and the Hive cache.
class ServicesRepositoryImpl implements ServicesRepository {
  ServicesRepositoryImpl({
    required this._dio,
    required this._cache,
    required this._logger,
  });

  final Dio _dio;
  final ServicesCache _cache;
  final AppLogger _logger;

  @override
  ServicesPage? cachedPage(
    ServicesQuery query, {
    required int page,
    int pageSize = ServicesRepository.defaultPageSize,
  }) {
    try {
      final cached = _cache.readPage(_cacheKey(query, page, pageSize));
      if (cached == null) return null;
      return ServicesPage(
        items: servicesFromJson(cached.items),
        page: page,
        hasMore: cached.hasMore,
        savedAt: cached.savedAt,
      );
    } on Object catch (error) {
      // An old/corrupt entry must never break the screen: treat as no cache.
      _logger.warning('Ignoring unreadable cached page', error: error);
      return null;
    }
  }

  @override
  Future<Result<ServicesPage>> fetchPage(
    ServicesQuery query, {
    required int page,
    int pageSize = ServicesRepository.defaultPageSize,
  }) {
    return runApiCall(() async {
      final response = await _dio.get<Map<String, Object?>>(
        '/services',
        queryParameters: _queryParameters(query, page, pageSize),
      );
      final json = response.data ?? const {};
      final items = json['items']! as List<Object?>;
      final hasMore = json['has_more']! as bool;

      // Parse FIRST: if the response is malformed this throws and nothing
      // bad gets cached.
      final result = ServicesPage(
        items: servicesFromJson(items),
        page: page,
        hasMore: hasMore,
      );
      await _saveQuietly(
        () => _cache.savePage(
          _cacheKey(query, page, pageSize),
          items: items,
          hasMore: hasMore,
        ),
      );
      return result;
    }, logger: _logger);
  }

  @override
  Future<Result<Service>> getService(String id) async {
    final result = await runApiCall(() async {
      final response = await _dio.get<Map<String, Object?>>('/services/$id');
      final json = response.data ?? const {};
      final service = serviceFromJson(json);
      await _saveQuietly(() => _cache.saveService(json));
      return service;
    }, logger: _logger);

    // Offline → show the last saved copy instead of an error.
    if (result case Err(:final failure) when failure is NetworkFailure) {
      final cached = _cache.readService(id);
      if (cached != null) return Ok(serviceFromJson(cached));
    }
    return result;
  }

  // ---------------------------------------------------------------------------

  /// Domain query → API parameters. Cents become the API's decimal prices;
  /// empty/unset filters are left out; `near` adds a rounded lat/lng.
  static Map<String, Object> _queryParameters(
    ServicesQuery query,
    int page,
    int pageSize,
  ) {
    final search = query.search.trim();
    return {
      'page': page,
      'size': pageSize,
      if (search.isNotEmpty) 'q': search,
      if (query.category != null) 'category': query.category!,
      if (query.minPriceCents != null) 'min_price': query.minPriceCents! / 100,
      if (query.maxPriceCents != null) 'max_price': query.maxPriceCents! / 100,
      // ~110 m precision: enough to sort by distance, stable cache keys as
      // the user moves a little, and we don't send their exact position.
      if (query.near case final near?) ...{
        'lat': near.latitude.toStringAsFixed(3),
        'lng': near.longitude.toStringAsFixed(3),
      },
    };
  }

  /// Stable key for one query + page, e.g. `category=Beauty&page=1&size=10`
  /// (sorted, so the same query always maps to the same entry).
  static String _cacheKey(ServicesQuery query, int page, int pageSize) {
    final entries = _queryParameters(query, page, pageSize).entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries.map((e) => '${e.key}=${e.value}').join('&');
  }

  /// Caching is a bonus: if writing fails, the fresh data is still returned.
  Future<void> _saveQuietly(Future<void> Function() save) async {
    try {
      await save();
    } on Object catch (error) {
      _logger.warning('Could not update the offline cache', error: error);
    }
  }
}
