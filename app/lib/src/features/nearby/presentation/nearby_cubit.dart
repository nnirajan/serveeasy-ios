import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/location/location_service.dart';
import '../../../core/presentation/load_status.dart';
import '../../services/domain/entities/service.dart';
import '../../services/domain/repositories/services_repository.dart';

// -----------------------------------------------------------------------------
// State
// -----------------------------------------------------------------------------

class NearbyState extends Equatable {
  const NearbyState({
    this.access,
    this.location,
    this.locationFailure,
    this.status = LoadStatus.initial,
    this.services = const [],
    this.failure,
    this.selectedProviderId,
  });

  /// null = still checking. Drives the permission banner.
  final LocationAccess? access;

  /// Latest known position (null until the first fix).
  final GeoPoint? location;

  /// Access granted but no fix (e.g. simulator without a location set).
  final AppFailure? locationFailure;

  /// Loading the services shown as pins.
  final LoadStatus status;
  final List<Service> services;
  final AppFailure? failure;

  /// The pin the user tapped → its provider's card is shown.
  final String? selectedProviderId;

  List<Service> get selectedServices => [
    for (final service in services)
      if (service.provider.id == selectedProviderId) service,
  ];

  NearbyState copyWith({
    LocationAccess? access,
    GeoPoint? location,
    AppFailure? Function()? locationFailure,
    LoadStatus? status,
    List<Service>? services,
    AppFailure? Function()? failure,
    String? Function()? selectedProviderId,
  }) => NearbyState(
    access: access ?? this.access,
    location: location ?? this.location,
    locationFailure: locationFailure != null
        ? locationFailure()
        : this.locationFailure,
    status: status ?? this.status,
    services: services ?? this.services,
    failure: failure != null ? failure() : this.failure,
    selectedProviderId: selectedProviderId != null
        ? selectedProviderId()
        : this.selectedProviderId,
  );

  @override
  List<Object?> get props => [
    access,
    location,
    locationFailure,
    status,
    services,
    failure,
    selectedProviderId,
  ];
}

// -----------------------------------------------------------------------------
// Cubit
// -----------------------------------------------------------------------------

/// Nearby map: location access → position → providers near it.
///
/// Works WITHOUT location too: providers are still shown (unsorted) with a
/// banner explaining how to enable location — a denied permission never
/// leaves an empty screen.
///
/// Battery: live updates run only while this cubit is alive. [close]
/// cancels the subscription → Swift `onCancel` → `stopUpdatingLocation`.
class NearbyCubit extends Cubit<NearbyState> {
  NearbyCubit({required this._location, required this._services})
    : super(const NearbyState());

  final LocationService _location;
  final ServicesRepository _services;

  StreamSubscription<GeoPoint>? _locationSubscription;

  /// Where the shown services were loaded for. Reload only after moving
  /// more than [reloadDistanceMeters] from it, not on every update.
  GeoPoint? _loadedNear;
  static const reloadDistanceMeters = 1000.0;

  /// Stale-response guard (same idea as ServicesCubit).
  int _requestId = 0;

  /// Screen opened. Opening "Nearby" is the moment the user expects to be
  /// asked (Apple HIG: ask in context), so a first-time user gets the
  /// prompt right away.
  Future<void> start() async {
    var access = await _location.access();
    if (access == LocationAccess.notDetermined) {
      access = await _location.requestAccess();
    }
    if (isClosed) return;
    emit(state.copyWith(access: access));

    if (access.isGranted) {
      await _startTracking();
    } else {
      await _loadServices(near: null);
    }
  }

  /// Back from Settings / app resumed: access may have changed either way.
  Future<void> recheckAccess() async {
    final access = await _location.access();
    if (isClosed || access == state.access) return;
    emit(state.copyWith(access: access));

    if (access.isGranted) {
      await _startTracking();
    } else {
      await _stopTracking();
    }
  }

  /// "Allow location" button (only shown while not determined).
  Future<void> requestAccess() async {
    final access = await _location.requestAccess();
    if (isClosed) return;
    emit(state.copyWith(access: access));
    if (access.isGranted) await _startTracking();
  }

  /// "Open Settings" (denied / Location Services off). On return,
  /// the page calls [recheckAccess].
  Future<void> openSettings() => _location.openSettings();

  /// Retry after a failed load.
  Future<void> retry() => _loadServices(near: state.location);

  void selectProvider(String? providerId) =>
      emit(state.copyWith(selectedProviderId: () => providerId));

  // ---------------------------------------------------------------------------

  Future<void> _startTracking() async {
    // One quick fix first, so the list is sorted as soon as possible…
    final result = await _location.currentLocation();
    if (isClosed) return;
    switch (result) {
      case Ok(:final value):
        emit(state.copyWith(location: value, locationFailure: () => null));
      case Err(:final failure):
        emit(state.copyWith(locationFailure: () => failure));
    }
    await _loadServices(near: state.location);

    // …then follow the user while the screen is open.
    if (isClosed || _locationSubscription != null) return;
    _locationSubscription = _location.watch().listen(
      _onLocation,
      onError: (Object error) {
        if (error is AppFailure) {
          emit(state.copyWith(locationFailure: () => error));
        }
      },
    );
  }

  Future<void> _stopTracking() async {
    await _locationSubscription?.cancel();
    _locationSubscription = null;
  }

  void _onLocation(GeoPoint point) {
    emit(state.copyWith(location: point, locationFailure: () => null));
    final loadedNear = _loadedNear;
    if (loadedNear == null ||
        loadedNear.distanceTo(point) > reloadDistanceMeters) {
      unawaited(_loadServices(near: point));
    }
  }

  Future<void> _loadServices({required GeoPoint? near}) async {
    final requestId = ++_requestId;
    final query = ServicesQuery(near: near);

    // Cached copy first (offline-first), then the network.
    // A map isn't paged: ask for everything nearby in one go (API max 50).
    const pageSize = ServicesRepository.maxPageSize;
    final cached = _services.cachedPage(query, page: 1, pageSize: pageSize);
    emit(
      state.copyWith(
        status: LoadStatus.loading,
        services: cached?.items,
        failure: () => null,
      ),
    );

    final result = await _services.fetchPage(
      query,
      page: 1,
      pageSize: pageSize,
    );
    if (isClosed || requestId != _requestId) return;

    switch (result) {
      case Ok(:final value):
        _loadedNear = near;
        emit(state.copyWith(status: LoadStatus.success, services: value.items));
      case Err(:final failure):
        emit(
          state.copyWith(status: LoadStatus.failure, failure: () => failure),
        );
    }
  }

  @override
  Future<void> close() async {
    await _stopTracking();
    return super.close();
  }
}
