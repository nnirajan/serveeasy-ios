import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/errors/result.dart';
import '../../../../core/presentation/load_status.dart';
import '../../domain/entities/service.dart';
import '../../domain/repositories/services_repository.dart';

class ServiceDetailState extends Equatable {
  const ServiceDetailState({
    this.status = LoadStatus.initial,
    this.service,
    this.failure,
  });

  final LoadStatus status;

  /// Shown whenever present — even while refreshing or after a failed
  /// refresh (stale but useful beats an error screen).
  final Service? service;
  final AppFailure? failure;

  @override
  List<Object?> get props => [status, service, failure];
}

/// One service's detail. One instance per screen visit (factory in DI).
class ServiceDetailCubit extends Cubit<ServiceDetailState> {
  /// [initial]: the service already known from the list, shown instantly.
  /// null when opened from a deep link → spinner until loaded.
  ServiceDetailCubit({
    required this._repository,
    required this.serviceId,
    Service? initial,
  }) : super(ServiceDetailState(service: initial));

  final ServicesRepository _repository;
  final String serviceId;

  /// Fresh copy from the API (the repository falls back to the cached copy
  /// when offline).
  Future<void> load() async {
    if (state.status.isLoading) return;
    emit(
      ServiceDetailState(status: LoadStatus.loading, service: state.service),
    );

    final result = await _repository.getService(serviceId);
    if (isClosed) return;

    emit(switch (result) {
      Ok(:final value) => ServiceDetailState(
        status: LoadStatus.success,
        service: value,
      ),
      // Keep showing what we had (from the list), plus the error.
      Err(:final failure) => ServiceDetailState(
        status: LoadStatus.failure,
        service: state.service,
        failure: failure,
      ),
    });
  }
}
