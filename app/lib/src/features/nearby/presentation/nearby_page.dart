import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/location/location_service.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/message_banner.dart';
import '../../../core/widgets/native_map.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/state_views.dart';
import '../../services/domain/entities/service.dart';
import '../../services/presentation/widgets/service_card.dart';
import 'nearby_cubit.dart';

/// Native MapKit map of providers, the user's position, and a card for the
/// tapped provider. Cubit from the route.
class NearbyPage extends StatefulWidget {
  const NearbyPage({super.key});

  @override
  State<NearbyPage> createState() => _NearbyPageState();
}

class _NearbyPageState extends State<NearbyPage> {
  NativeMapController? _map;

  /// The user may change the permission in Settings and come back: check
  /// again on every return to the foreground.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () => context.read<NearbyCubit>().recheckAccess(),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // late final: create it now, not on first use.
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NearbyCubit>().state;
    final cubit = context.read<NearbyCubit>();
    final location = state.location;

    return Scaffold(
      appBar: AppBar(title: const Text('Nearby')),
      body: Column(
        children: [
          const OfflineBanner(),
          _AccessBanner(state: state),
          if (state.failure != null && state.services.isNotEmpty)
            MessageBanner(state.failure!.message, isError: true),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: NativeMap(
                    markers: _markers(state.services),
                    showsUserLocation: state.access?.isGranted ?? false,
                    selectedMarkerId: state.selectedProviderId,
                    onMarkerTapped: cubit.selectProvider,
                    onCreated: (controller) => _map = controller,
                  ),
                ),
                if (state.status.isLoading)
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                // Nothing to show at all → full error with Retry over the map.
                if (state.failure != null && state.services.isEmpty)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Theme.of(context).colorScheme.surface,
                      child: ErrorView(
                        message: state.failure!.message,
                        onRetry: cubit.retry,
                      ),
                    ),
                  ),
                if (location != null)
                  Positioned(
                    right: AppSpacing.m,
                    top: AppSpacing.m,
                    child: FloatingActionButton.small(
                      heroTag: null,
                      tooltip: 'Show my location',
                      onPressed: () => _map?.focus(location),
                      child: const Icon(Icons.my_location),
                    ),
                  ),
                if (state.selectedServices.isNotEmpty)
                  Positioned(
                    left: AppSpacing.m,
                    right: AppSpacing.m,
                    bottom: AppSpacing.m,
                    child: _ProviderCard(
                      services: state.selectedServices,
                      onClose: () => cubit.selectProvider(null),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One pin per provider (a provider offers several services at one
  /// address). Equatable markers → the map only resends when they change.
  static List<MapMarker> _markers(List<Service> services) {
    final byProvider = <String, List<Service>>{};
    for (final service in services) {
      byProvider.putIfAbsent(service.provider.id, () => []).add(service);
    }
    return [
      for (final group in byProvider.values)
        MapMarker(
          id: group.first.provider.id,
          title: group.first.provider.name,
          subtitle: group.length == 1
              ? group.first.name
              : '${group.length} services',
          position: GeoPoint(
            group.first.provider.latitude,
            group.first.provider.longitude,
          ),
          category: group.first.category,
        ),
    ];
  }
}

/// Explains the location state and offers the one action that helps.
class _AccessBanner extends StatelessWidget {
  const _AccessBanner({required this.state});

  final NearbyState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<NearbyCubit>();
    final (
      String message,
      String? action,
      VoidCallback? onAction,
    ) = switch (state.access) {
      null || LocationAccess.granted => (
        state.locationFailure?.message ?? '',
        null,
        null,
      ),
      LocationAccess.notDetermined => (
        'Allow location to see providers sorted by distance.',
        'Allow',
        cubit.requestAccess,
      ),
      LocationAccess.denied => (
        'Location is off for ServeEasy. Turn it on to sort providers '
            'by distance.',
        'Open Settings',
        cubit.openSettings,
      ),
      // Parental controls / MDM: Settings can't fix it, so no button.
      LocationAccess.restricted => (
        'Location access is restricted on this device.',
        null,
        null,
      ),
      LocationAccess.servicesDisabled => (
        'Location Services are off. Turn them on in Settings › '
            'Privacy & Security.',
        'Open Settings',
        cubit.openSettings,
      ),
    };
    if (message.isEmpty) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        child: Row(
          children: [
            Icon(
              Icons.location_off_outlined,
              color: colors.onSecondaryContainer,
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: colors.onSecondaryContainer),
              ),
            ),
            if (action != null)
              TextButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      ),
    );
  }
}

/// The tapped provider and its services; tap one → service detail.
class _ProviderCard extends StatelessWidget {
  const _ProviderCard({required this.services, required this.onClose});

  final List<Service> services;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final provider = services.first.provider;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      elevation: 4,
      child: ConstrainedBox(
        // Never cover the whole map, even with large Dynamic Type.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.m,
                AppSpacing.s,
                0,
                0,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(provider.name, style: textTheme.titleMedium),
                        Text(provider.address, style: textTheme.bodySmall),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(AppSpacing.s),
                children: [
                  for (final service in services)
                    ServiceCard(
                      service: service,
                      onTap: () => context.push(
                        Routes.serviceDetail(service.id),
                        extra: service,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
