import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/connectivity/connectivity_cubit.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/location/location_service.dart';
import '../../../../core/presentation/load_status.dart';
import '../../domain/entities/service.dart';
import '../../domain/repositories/services_repository.dart';

// -----------------------------------------------------------------------------
// State
// -----------------------------------------------------------------------------

class ServicesState extends Equatable {
  const ServicesState({
    this.query = const ServicesQuery(),
    this.items = const [],
    this.status = LoadStatus.initial,
    this.page = 0,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    this.failure,
    this.savedAt,
    this.isLocating = false,
    this.locationFailure,
  });

  final ServicesQuery query;
  final List<Service> items;

  /// First-page status. The UI shows a full-screen spinner/error only when
  /// [items] is empty; otherwise it keeps showing the items.
  final LoadStatus status;

  /// Last page loaded (0 = none yet).
  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;
  final AppFailure? failure;

  /// Non-null while [items] come from the offline cache.
  final DateTime? savedAt;

  bool get isShowingCache => savedAt != null;

  /// "Nearest first" is on (the query carries the user's position).
  bool get sortsByDistance => query.near != null;

  /// Getting a position for "Nearest first" (spinner on the chip).
  final bool isLocating;

  /// Why "Nearest first" couldn't turn on. One-off: the page shows it as a
  /// snackbar, then the next attempt clears it.
  final AppFailure? locationFailure;

  ServicesState copyWith({
    ServicesQuery? query,
    List<Service>? items,
    LoadStatus? status,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    // Nullable fields use a function so they can be set back to null:
    // copyWith(failure: () => null).
    AppFailure? Function()? failure,
    DateTime? Function()? savedAt,
    bool? isLocating,
    AppFailure? Function()? locationFailure,
  }) => ServicesState(
    query: query ?? this.query,
    items: items ?? this.items,
    status: status ?? this.status,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    failure: failure != null ? failure() : this.failure,
    savedAt: savedAt != null ? savedAt() : this.savedAt,
    isLocating: isLocating ?? this.isLocating,
    locationFailure: locationFailure != null
        ? locationFailure()
        : this.locationFailure,
  );

  @override
  List<Object?> get props => [
    query,
    items,
    status,
    page,
    hasMore,
    isLoadingMore,
    loadMoreFailed,
    failure,
    savedAt,
    isLocating,
    locationFailure,
  ];
}

// -----------------------------------------------------------------------------
// Cubit
// -----------------------------------------------------------------------------

/// Services list: offline-first paging, search, filters, refresh.
class ServicesCubit extends Cubit<ServicesState> {
  ServicesCubit({
    required this._repository,
    required this._location,
    required ConnectivityCubit connectivity,
    this.searchDebounce = const Duration(milliseconds: 400),
  }) : super(const ServicesState()) {
    // Back online → refresh if we were showing cached data or an error.
    _connectivitySubscription = connectivity.stream.listen((online) {
      if (online && (state.isShowingCache || state.failure != null)) {
        unawaited(refresh());
      }
    });
  }

  final ServicesRepository _repository;
  final LocationService _location;
  final Duration searchDebounce;
  late final StreamSubscription<bool> _connectivitySubscription;
  Timer? _searchTimer;

  /// Incremented for every first-page request. A response whose number is
  /// no longer current (the user typed again meanwhile) is ignored.
  int _requestId = 0;

  /// Screen opened.
  Future<void> load() => _loadFirstPage(state.query);

  /// Pull-to-refresh. Returns when done, so the refresh spinner can stop.
  Future<void> refresh() => _loadFirstPage(state.query, keepItems: true);

  /// Search field changed: reload 400 ms after the last keystroke.
  void searchChanged(String text) {
    _searchTimer?.cancel();
    _searchTimer = Timer(searchDebounce, () {
      final query = ServicesQuery(
        search: text,
        category: state.query.category,
        minPriceCents: state.query.minPriceCents,
        maxPriceCents: state.query.maxPriceCents,
        near: state.query.near, // keep "Nearest first" while searching
      );
      if (query != state.query) unawaited(_loadFirstPage(query));
    });
  }

  /// Filter sheet applied (null = no filter).
  void applyFilters({
    String? category,
    int? minPriceCents,
    int? maxPriceCents,
  }) {
    final query = ServicesQuery(
      search: state.query.search,
      category: category,
      minPriceCents: minPriceCents,
      maxPriceCents: maxPriceCents,
      near: state.query.near, // sorting isn't a filter: clearing keeps it
    );
    if (query != state.query) unawaited(_loadFirstPage(query));
  }

  void clearFilters() => applyFilters();

  /// "Nearest first" chip. On: ask for location if never asked, take ONE
  /// fix (no live tracking for a list), reload sorted by distance.
  /// Off: reload in the server's default order.
  Future<void> setSortByDistance({required bool enabled}) async {
    if (!enabled) {
      await _loadFirstPage(_queryNear(null));
      return;
    }
    if (state.isLocating) return;
    emit(state.copyWith(isLocating: true, locationFailure: () => null));

    var access = await _location.access();
    if (access == LocationAccess.notDetermined) {
      access = await _location.requestAccess();
    }
    if (isClosed) return;
    if (!access.isGranted) {
      emit(
        state.copyWith(
          isLocating: false,
          locationFailure: () => _accessFailure(access),
        ),
      );
      return;
    }

    final result = await _location.currentLocation();
    if (isClosed) return;
    switch (result) {
      case Ok(:final value):
        emit(state.copyWith(isLocating: false));
        await _loadFirstPage(_queryNear(value));
      case Err(:final failure):
        emit(state.copyWith(isLocating: false, locationFailure: () => failure));
    }
  }

  /// Snackbar action when location is denied.
  Future<void> openLocationSettings() => _location.openSettings();

  ServicesQuery _queryNear(GeoPoint? near) => ServicesQuery(
    search: state.query.search,
    category: state.query.category,
    minPriceCents: state.query.minPriceCents,
    maxPriceCents: state.query.maxPriceCents,
    near: near,
  );

  static AppFailure _accessFailure(LocationAccess access) => switch (access) {
    LocationAccess.restricted => const PermissionFailure(
      'Location access is restricted on this device.',
      isRestricted: true,
    ),
    LocationAccess.servicesDisabled => const PermissionFailure(
      'Location Services are off. Turn them on to sort by distance.',
    ),
    _ => const PermissionFailure(
      'Allow location for ServeEasy in Settings to sort by distance.',
    ),
  };

  /// Infinite scroll: the list is near its end.
  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.status.isLoading) return;

    final requestId = _requestId; // a new search cancels this page too
    final nextPage = state.page + 1;
    emit(state.copyWith(isLoadingMore: true, loadMoreFailed: false));

    final result = await _repository.fetchPage(state.query, page: nextPage);
    if (isClosed || requestId != _requestId) return;

    emit(switch (result) {
      Ok(:final value) => state.copyWith(
        items: [...state.items, ...value.items],
        page: nextPage,
        hasMore: value.hasMore,
        isLoadingMore: false,
      ),
      Err() => state.copyWith(isLoadingMore: false, loadMoreFailed: true),
    });
  }

  /// Cache first (instant), then network.
  Future<void> _loadFirstPage(
    ServicesQuery query, {
    bool keepItems = false,
  }) async {
    final requestId = ++_requestId;
    if (keepItems) {
      // Refresh: keep the current list exactly as it is (no jump) until the
      // fresh page 1 arrives; only show that a refresh is running.
      emit(
        state.copyWith(
          status: LoadStatus.loading,
          isLoadingMore: false,
          loadMoreFailed: false,
          failure: () => null,
        ),
      );
    } else {
      // First open or new search/filters: show the cached page right away
      // (instant, works offline), otherwise start from an empty list.
      final cached = _repository.cachedPage(query, page: 1);
      emit(
        state.copyWith(
          query: query,
          status: LoadStatus.loading,
          items: cached?.items ?? const [],
          page: cached != null ? 1 : 0,
          hasMore: cached?.hasMore ?? false,
          savedAt: () => cached?.savedAt,
          isLoadingMore: false,
          loadMoreFailed: false,
          failure: () => null,
        ),
      );
    }

    final result = await _repository.fetchPage(query, page: 1);
    if (isClosed || requestId != _requestId) return; // stale response

    emit(switch (result) {
      Ok(:final value) => state.copyWith(
        status: LoadStatus.success,
        items: value.items,
        page: 1,
        hasMore: value.hasMore,
        savedAt: () => null, // fresh data
      ),
      // Keep whatever items we have (cache); the UI decides how to show it.
      Err(:final failure) => state.copyWith(
        status: LoadStatus.failure,
        failure: () => failure,
      ),
    });
  }

  @override
  Future<void> close() async {
    _searchTimer?.cancel();
    await _connectivitySubscription.cancel();
    return super.close();
  }
}
