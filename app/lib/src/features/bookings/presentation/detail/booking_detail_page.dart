import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/connectivity/connectivity_cubit.dart';
import '../../../../core/formatting/formatters.dart';
import '../../../../core/presentation/load_status.dart';
import '../../../../core/presentation/text_scale.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/message_banner.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/entities/booking.dart';
import '../widgets/booking_status_chip.dart';
import 'booking_detail_cubit.dart';

/// Booking detail: summary, status timeline, Cancel. Cubit from the route.
class BookingDetailPage extends StatelessWidget {
  const BookingDetailPage({this.onClose, super.key});

  /// Set when shown in the iPad split pane: there is nothing to pop back
  /// to there, so the bar shows a close (✕) button instead of a back arrow.
  /// null on the full-screen route (iPhone), which keeps its back arrow.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<BookingDetailCubit, BookingDetailState>(
      // One-off feedback when a cancel succeeds.
      listenWhen: (previous, current) =>
          previous.cancelStatus != current.cancelStatus &&
          current.cancelStatus == LoadStatus.success,
      listener: (context, state) => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Booking cancelled.'))),
      builder: (context, state) {
        final booking = state.booking;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Booking'),
            actions: [
              if (onClose != null)
                IconButton(
                  tooltip: 'Close booking',
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          body: Column(
            children: [
              const OfflineBanner(),
              Expanded(
                child: switch (booking) {
                  // Nothing to show yet (deep link): error or spinner.
                  null when state.failure != null => ErrorView(
                    title: 'Couldn’t load booking',
                    message: state.failure!.message,
                    onRetry: context.read<BookingDetailCubit>().load,
                  ),
                  null => const LoadingView(label: 'Loading booking'),
                  final booking => _Content(booking: booking, state: state),
                },
              ),
            ],
          ),
          // Only when cancelling is allowed, or to show why it just failed.
          bottomNavigationBar: state.canCancel || state.cancelFailure != null
              ? _CancelBar(state: state)
              : null,
        );
      },
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.booking, required this.state});

  final Booking booking;
  final BookingDetailState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<BookingDetailCubit>();
    // UTC in the domain → device time for display.
    final day = DateFormat.yMMMMEEEEd().format(booking.startsAt.toLocal());
    final from = DateFormat.jm().format(booking.startsAt.toLocal());
    final to = DateFormat.jm().format(booking.endsAt.toLocal());

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: cubit.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.m),
            children: [
              // Refresh failed but we still have a copy (e.g. offline cache).
              if (state.failure != null) ...[
                MessageBanner(
                  'Couldn’t refresh: ${state.failure!.message}',
                  isError: true,
                ),
                const SizedBox(height: AppSpacing.m),
              ],
              // Large text: chip under the title (see TextScaleX).
              if (context.usesLargeText) ...[
                Text(booking.serviceName, style: theme.textTheme.headlineSmall),
                const SizedBox(height: AppSpacing.xs),
                // The column stretches children; keep the chip its own size.
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: BookingStatusChip(booking.status),
                ),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        booking.serviceName,
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s),
                    BookingStatusChip(booking.status),
                  ],
                ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                booking.providerName,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.l),
              _InfoRow(icon: Icons.event, text: day),
              _InfoRow(icon: Icons.schedule, text: '$from – $to'),
              _InfoRow(
                icon: Icons.payments_outlined,
                text: Formatters.price(booking.priceCents),
              ),
              if (booking.notes case final notes?) ...[
                const SizedBox(height: AppSpacing.l),
                const _SectionTitle('Notes'),
                Text(notes),
              ],
              const SizedBox(height: AppSpacing.l),
              const _SectionTitle('Status'),
              _Timeline(booking: booking),
            ],
          ),
        ),
        if (state.status.isLoading)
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

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s),
    child: Row(
      children: [
        // Decorative: the text says it all for VoiceOver.
        ExcludeSemantics(child: Icon(icon, size: 20)),
        const SizedBox(width: AppSpacing.s),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// Every status the booking has had, oldest first; the latest is
/// highlighted. E.g. Pending 9:00 → Confirmed 9:05 → Cancelled 9:30.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries = booking.timeline;

    return Column(
      children: [
        for (final (index, entry) in entries.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Dot + connecting line (decorative).
                ExcludeSemantics(
                  child: SizedBox(
                    width: 24,
                    child: Column(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.only(top: 4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: index == entries.length - 1
                                ? colors.primary
                                : colors.outline,
                          ),
                        ),
                        if (index < entries.length - 1)
                          Expanded(
                            child: Container(width: 2, color: colors.outline),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.m),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          BookingStatusChip.label(entry.status),
                          style: index == entries.length - 1
                              ? theme.textTheme.titleSmall
                              : theme.textTheme.bodyMedium,
                        ),
                        Text(
                          DateFormat.MMMd().add_jm().format(entry.at.toLocal()),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Sticky bottom: cancel error (incl. 409), offline hint, Cancel button.
class _CancelBar extends StatelessWidget {
  const _CancelBar({required this.state});

  final BookingDetailState state;

  Future<void> _confirmCancel(BuildContext context) async {
    final cubit = context.read<BookingDetailCubit>();
    // .adaptive → iOS-style alert shape on iPhone/iPad.
    final confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: const Text('Cancel this booking?'),
        content: const Text('The provider will be told. This can’t be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep booking'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );
    // Dismissed or "Keep" → nothing happens.
    if (confirmed ?? false) await cubit.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final online = context.select((ConnectivityCubit cubit) => cubit.state);
    final cancelling = state.cancelStatus.isLoading;
    final failure = state.cancelFailure;
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (failure != null) ...[
              MessageBanner(failure.message, isError: true),
              const SizedBox(height: AppSpacing.s),
            ],
            if (state.canCancel) ...[
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.error,
                  side: BorderSide(color: colors.error),
                ),
                // Brief: offline → block server actions.
                onPressed: online && !cancelling
                    ? () => _confirmCancel(context)
                    : null,
                child: cancelling
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: 'Cancelling',
                        ),
                      )
                    : const Text('Cancel booking'),
              ),
              if (!online) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'You’re offline. Connect to cancel.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
