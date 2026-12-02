import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/connectivity/connectivity_cubit.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/presentation/load_status.dart';
import '../../domain/entities/booking.dart';
import '../../domain/repositories/bookings_repository.dart';

// -----------------------------------------------------------------------------
// State
// -----------------------------------------------------------------------------

class BookingsState extends Equatable {
  const BookingsState({
    this.items = const [],
    this.status = LoadStatus.initial,
    this.page = 0,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreFailed = false,
    this.failure,
    this.savedAt,
  });

  final List<Booking> items;

  /// First-page status (see ServicesState: items stay visible while
  /// refreshing or after a failed refresh).
  final LoadStatus status;

  final int page;
  final bool hasMore;
  final bool isLoadingMore;
  final bool loadMoreFailed;
  final AppFailure? failure;

  /// Non-null while [items] come from the offline cache.
  final DateTime? savedAt;

  bool get isShowingCache => savedAt != null;

  // Derived view states — computed from the data, never stored, so they
  // can't disagree with [items] (e.g. after a live update adds a booking).

  /// Nothing to show yet and still working → full-screen spinner.
  bool get showLoading => items.isEmpty && !status.isFinished;

  /// Nothing to show and the load failed → full-screen error + Retry.
  bool get showError => items.isEmpty && status == LoadStatus.failure;

  /// Loaded fine, and there really are no bookings in this tab.
  bool get showEmpty => items.isEmpty && status == LoadStatus.success;

  BookingsState copyWith({
    List<Booking>? items,
    LoadStatus? status,
    int? page,
    bool? hasMore,
    bool? isLoadingMore,
    bool? loadMoreFailed,
    AppFailure? Function()? failure,
    DateTime? Function()? savedAt,
  }) => BookingsState(
    items: items ?? this.items,
    status: status ?? this.status,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    failure: failure != null ? failure() : this.failure,
    savedAt: savedAt != null ? savedAt() : this.savedAt,
  );

  @override
  List<Object?> get props => [
    items,
    status,
    page,
    hasMore,
    isLoadingMore,
    loadMoreFailed,
    failure,
    savedAt,
  ];
}

// -----------------------------------------------------------------------------
// Cubit
// -----------------------------------------------------------------------------

/// One tab of "My bookings" (one cubit per tab, each with its own list,
/// paging and cache). Offline-first, like ServicesCubit.
class BookingsCubit extends Cubit<BookingsState> {
  BookingsCubit({
    required this._repository,
    required this.tab,
    required ConnectivityCubit connectivity,
  }) : super(const BookingsState()) {
    // Back online → refresh if we were showing cached data or an error.
    _connectivitySubscription = connectivity.stream.listen((online) {
      if (online && (state.isShowingCache || state.failure != null)) {
        unawaited(refresh());
      }
    });
    // A booking changed somewhere (created / cancelled here, or a live
    // status update) → refresh this tab if it's affected.
    _changesSubscription = _repository.changes.listen((booking) {
      if (_affects(booking)) unawaited(refresh());
    });
    // Live connection (re)opened: updates sent while it was down are lost,
    // so refetch. Only once the tab has loaded (load() owns the first fetch).
    _resyncSubscription = _repository.resynced.listen((_) {
      if (state.status != LoadStatus.initial) unawaited(refresh());
    });
  }

  final BookingsRepository _repository;
  final BookingsTab tab;
  late final StreamSubscription<bool> _connectivitySubscription;
  late final StreamSubscription<Booking> _changesSubscription;
  late final StreamSubscription<void> _resyncSubscription;

  /// A refresh started while an older request runs makes the older answer
  /// stale; it's dropped.
  int _requestId = 0;

  /// Tab first shown: cached page instantly, then the network.
  Future<void> load() async {
    final cached = _repository.cachedPage(tab, page: 1);
    if (cached != null) {
      emit(
        state.copyWith(
          items: cached.items,
          page: 1,
          hasMore: cached.hasMore,
          savedAt: () => cached.savedAt,
        ),
      );
    }
    await refresh();
  }

  /// Pull-to-refresh, Retry, back online, a booking changed. Keeps the
  /// current list until page 1 arrives.
  Future<void> refresh() async {
    final requestId = ++_requestId;
    emit(
      state.copyWith(
        status: LoadStatus.loading,
        isLoadingMore: false,
        loadMoreFailed: false,
        failure: () => null,
      ),
    );

    final result = await _repository.fetchPage(tab, page: 1);
    if (isClosed || requestId != _requestId) return;

    emit(switch (result) {
      Ok(:final value) => state.copyWith(
        status: LoadStatus.success,
        items: value.items,
        page: 1,
        hasMore: value.hasMore,
        savedAt: () => null,
      ),
      Err(:final failure) => state.copyWith(
        status: LoadStatus.failure,
        failure: () => failure,
      ),
    });
  }

  /// Infinite scroll: the list is near its end.
  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.status.isLoading) return;

    final requestId = _requestId; // a refresh meanwhile cancels this page
    final nextPage = state.page + 1;
    emit(state.copyWith(isLoadingMore: true, loadMoreFailed: false));

    final result = await _repository.fetchPage(tab, page: nextPage);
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

  /// This tab must reload if the booking now belongs here (e.g. a new
  /// booking → Upcoming) or is currently listed here and may have to leave
  /// (cancelled → leaves Upcoming). Other tabs ignore the event.
  bool _affects(Booking booking) =>
      tab.contains(booking.status) ||
      state.items.any((item) => item.id == booking.id);

  @override
  Future<void> close() async {
    await _changesSubscription.cancel();
    await _resyncSubscription.cancel();
    await _connectivitySubscription.cancel();
    return super.close();
  }
}
