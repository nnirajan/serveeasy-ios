import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/connectivity/connectivity_cubit.dart';
import '../../../../core/formatting/formatters.dart';
import '../../../../core/presentation/text_scale.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/entities/service.dart';
import 'service_detail_cubit.dart';

class ServiceDetailPage extends StatelessWidget {
  const ServiceDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ServiceDetailCubit, ServiceDetailState>(
      builder: (context, state) {
        final service = state.service;
        return Scaffold(
          appBar: AppBar(title: Text(service?.name ?? 'Service')),
          body: switch (service) {
            // Nothing to show yet (deep link): error or spinner.
            null when state.failure != null => ErrorView(
              message: state.failure!.message,
              onRetry: context.read<ServiceDetailCubit>().load,
            ),
            null => const LoadingView(label: 'Loading service'),
            final service => _Content(
              service: service,
              refreshing: state.status.isLoading,
            ),
          },
          // Sticky bottom area, only once we have a service.
          bottomNavigationBar: service == null
              ? null
              : _BookingBar(service: service),
        );
      },
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.service, required this.refreshing});

  final Service service;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = Semantics(
      header: true,
      child: Text(service.name, style: theme.textTheme.headlineSmall),
    );
    final price = Text(
      Formatters.price(service.priceCents),
      style: theme.textTheme.titleLarge?.copyWith(color: colors.primary),
    );

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.l),
          children: [
            _HeaderImage(url: service.imageUrl),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.m,
                children: [
                  // Large text: price under the title (see TextScaleX).
                  // Two plain layouts, not one Flex: a flex child inside a
                  // vertical scroll view has no finite height to fill.
                  if (context.usesLargeText) ...[
                    title,
                    price,
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.m,
                      children: [
                        Expanded(child: title),
                        price,
                      ],
                    ),
                  Wrap(
                    spacing: AppSpacing.s,
                    runSpacing: AppSpacing.s,
                    children: [
                      _InfoChip(
                        icon: Icons.category_outlined,
                        label: service.category,
                      ),
                      _InfoChip(
                        icon: Icons.schedule,
                        label: Formatters.duration(service.duration),
                      ),
                      _InfoChip(
                        icon: service.isBookable
                            ? Icons.check_circle_outline
                            : Icons.block,
                        label: service.isBookable ? 'Available' : 'Unavailable',
                        color: service.isBookable
                            ? colors.primary
                            : colors.error,
                      ),
                    ],
                  ),
                  _Section(title: 'About', child: Text(service.description)),
                  _Section(
                    title: 'Provider',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.xs,
                      children: [
                        _IconLine(
                          icon: Icons.storefront_outlined,
                          text: service.provider.name,
                        ),
                        _IconLine(
                          icon: Icons.place_outlined,
                          text: service.provider.address,
                        ),
                        if (service.distanceKm != null)
                          _IconLine(
                            icon: Icons.near_me_outlined,
                            text:
                                '${Formatters.distance(service.distanceKm!)} away',
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        // Background refresh over the data already shown.
        if (refreshing)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }
}

/// Bottom area: offline banner (the shell's banner is hidden on detail pages)
/// and the Book button, disabled with a reason when booking isn't possible.
class _BookingBar extends StatelessWidget {
  const _BookingBar({required this.service});

  final Service service;

  @override
  Widget build(BuildContext context) {
    final online = context.select((ConnectivityCubit c) => c.state);
    final reason = !service.isBookable
        ? 'This service is currently unavailable.'
        : !online
        ? 'Booking needs a connection.'
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const OfflineBanner(),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.m),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s,
              children: [
                FilledButton(
                  onPressed: reason != null
                      ? null
                      : () => context.push(
                          Routes.createBooking(service.id),
                          extra: service,
                        ),
                  child: const Text('Book this service'),
                ),
                if (reason != null)
                  Text(
                    reason,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HeaderImage extends StatelessWidget {
  const _HeaderImage({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Icon(
        Icons.home_repair_service_outlined,
        size: 48,
        color: colors.onSurfaceVariant,
      ),
    );
    // Decode at the displayed width in physical pixels (not the original).
    final width = MediaQuery.sizeOf(context).width;
    final cacheWidth = (width * MediaQuery.devicePixelRatioOf(context)).round();

    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                memCacheWidth: cacheWidth,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(label, style: color == null ? null : TextStyle(color: color)),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        child,
      ],
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AppSpacing.s,
      children: [
        ExcludeSemantics(
          child: Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Expanded(child: Text(text)),
      ],
    );
  }
}
