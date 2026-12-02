import 'package:equatable/equatable.dart';

import '../../../../core/errors/result.dart';
import '../../../../core/location/geo_point.dart';
import '../entities/service.dart';

/// What the user is looking for. Value type: two equal queries share a cache
/// entry, and the cubit can tell whether the query really changed.
class ServicesQuery extends Equatable {
  const ServicesQuery({
    this.search = '',
    this.category,
    this.minPriceCents,
    this.maxPriceCents,
    this.near,
  });

  final String search;

  /// null = all categories.
  final String? category;

  /// Price range in cents (null = no bound).
  final int? minPriceCents;
  final int? maxPriceCents;

  /// Set → results sorted nearest first, each with `distanceKm`.
  final GeoPoint? near;

  bool get hasFilters =>
      category != null || minPriceCents != null || maxPriceCents != null;

  @override
  List<Object?> get props => [
    search,
    category,
    minPriceCents,
    maxPriceCents,
    near,
  ];
}

/// One page of results (pages start at 1).
class ServicesPage extends Equatable {
  const ServicesPage({
    required this.items,
    required this.page,
    required this.hasMore,
    this.savedAt,
  });

  final List<Service> items;
  final int page;

  /// More pages exist → the list keeps loading on scroll (infinite scroll).
  final bool hasMore;

  /// Set when the page comes from the offline cache: when it was saved.
  final DateTime? savedAt;

  bool get isFromCache => savedAt != null;

  @override
  List<Object?> get props => [items, page, hasMore, savedAt];
}

/// Services catalogue: browse, search, filter, detail. Offline-first.
abstract interface class ServicesRepository {
  /// The list scrolls in pages of 10. The map passes a bigger [pageSize]
  /// (API maximum 50): it needs every nearby provider at once.
  static const defaultPageSize = 10;
  static const maxPageSize = 50;

  /// The last saved copy of this page, or null. Synchronous and instant —
  /// shown immediately while [fetchPage] runs.
  ServicesPage? cachedPage(
    ServicesQuery query, {
    required int page,
    int pageSize = defaultPageSize,
  });

  /// From the API; on success the page is also saved for offline use.
  Future<Result<ServicesPage>> fetchPage(
    ServicesQuery query, {
    required int page,
    int pageSize = defaultPageSize,
  });

  /// Detail from the API, falling back to the cached copy when offline.
  Future<Result<Service>> getService(String id);
}
