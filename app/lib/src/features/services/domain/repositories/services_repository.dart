import 'package:equatable/equatable.dart';

import '../../../../core/errors/result.dart';
import '../entities/service.dart';

/// What the user is looking for. Value type: two equal queries share a cache
/// entry, and the cubit can tell whether the query really changed.
class ServicesQuery extends Equatable {
  const ServicesQuery({
    this.search = '',
    this.category,
    this.minPriceCents,
    this.maxPriceCents,
  });

  final String search;

  /// null = all categories.
  final String? category;

  /// Price range in cents (null = no bound).
  final int? minPriceCents;
  final int? maxPriceCents;

  bool get hasFilters =>
      category != null || minPriceCents != null || maxPriceCents != null;

  @override
  List<Object?> get props => [search, category, minPriceCents, maxPriceCents];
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
  /// The last saved copy of this page, or null. Synchronous and instant —
  /// shown immediately while [fetchPage] runs.
  ServicesPage? cachedPage(ServicesQuery query, {required int page});

  /// From the API; on success the page is also saved for offline use.
  Future<Result<ServicesPage>> fetchPage(
    ServicesQuery query, {
    required int page,
  });

  /// Detail from the API, falling back to the cached copy when offline.
  Future<Result<Service>> getService(String id);
}
