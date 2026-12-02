import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/formatting/formatters.dart';
import '../../../../core/presentation/text_scale.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/entities/service.dart';

/// One row in the services list.
class ServiceCard extends StatelessWidget {
  const ServiceCard({required this.service, required this.onTap, super.key});

  final Service service;
  final VoidCallback onTap;

  static const _imageSize = 72.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unavailable = !service.isBookable;

    final meta = [
      service.category,
      Formatters.duration(service.duration),
      if (service.distanceKm != null) Formatters.distance(service.distanceKm!),
    ].join(' · ');

    // Accessibility text sizes: a three-column row would leave the title a
    // few letters wide, so the card stacks instead.
    final isLargeText = context.usesLargeText;

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Text(
          service.name,
          style: theme.textTheme.titleMedium,
          maxLines: isLargeText ? 3 : 2,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          service.provider.name,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
          maxLines: isLargeText ? 2 : 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          meta,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );

    final price = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: AppSpacing.xs,
      children: [
        Text(
          Formatters.price(service.priceCents),
          style: theme.textTheme.titleMedium?.copyWith(color: colors.primary),
        ),
        if (unavailable)
          Text(
            'Unavailable',
            style: theme.textTheme.labelSmall?.copyWith(color: colors.error),
          ),
      ],
    );

    return Semantics(
      // One clear VoiceOver sentence instead of many fragments.
      label:
          '${service.name}, ${service.provider.name}, '
          '${Formatters.price(service.priceCents)}, $meta'
          '${unavailable ? ', unavailable' : ''}',
      button: true,
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Opacity(
            // Inactive services stay visible but clearly greyed out.
            opacity: unavailable ? 0.55 : 1,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.m),
              child: isLargeText
                  // Accessibility sizes: stack, so the text gets the full
                  // width instead of a sliver between image and price.
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.s,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Thumbnail(url: service.imageUrl, size: _imageSize),
                            const Spacer(),
                            price,
                          ],
                        ),
                        details,
                      ],
                    )
                  : Row(
                      spacing: AppSpacing.m,
                      children: [
                        _Thumbnail(url: service.imageUrl, size: _imageSize),
                        Expanded(child: details),
                        price,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cached, resized photo with a placeholder icon (no URL, loading, or error).
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.url, required this.size});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Icon(
        Icons.home_repair_service_outlined,
        color: colors.onSurfaceVariant,
      ),
    );
    // Decode at display size (in physical pixels), not the 600px original:
    // far less memory per row (brief: images cached and resized).
    final cachePixels = (size * MediaQuery.devicePixelRatioOf(context)).round();

    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                memCacheWidth: cachePixels,
                memCacheHeight: cachePixels,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
