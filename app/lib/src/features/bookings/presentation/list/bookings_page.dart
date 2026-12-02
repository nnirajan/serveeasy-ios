import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/di/injector.dart';
import '../../../../core/formatting/formatters.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/message_banner.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/entities/booking.dart';
import '../../domain/repositories/bookings_repository.dart';
import '../widgets/booking_status_chip.dart';
import 'bookings_cubit.dart';

/// "My bookings": Upcoming / Completed / Cancelled tabs.
class BookingsPage extends StatelessWidget {
  const BookingsPage({super.key});

  static String _title(BookingsTab tab) => switch (tab) {
    BookingsTab.upcoming => 'Upcoming',
    BookingsTab.completed => 'Completed',
    BookingsTab.cancelled => 'Cancelled',
  };

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: BookingsTab.values.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My bookings'),
          bottom: TabBar(
            tabs: [
              for (final tab in BookingsTab.values) Tab(text: _title(tab)),
            ],
          ),
        ),
        body: Column(
          children: [
            const OfflineBanner(),
            Expanded(
              child: TabBarView(
                children: [
                  for (final tab in BookingsTab.values)
                    // One cubit per tab, created when the tab is first shown.
                    BlocProvider(
                      create: (_) => getIt<BookingsCubit>(param1: tab)..load(),
                      child: _TabList(tab: tab),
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

/// One tab's list with all its states.
class _TabList extends StatefulWidget {
  const _TabList({required this.tab});

  final BookingsTab tab;

  @override
  State<_TabList> createState() => _TabListState();
}

class _TabListState extends State<_TabList>
        // TabBarView disposes off-screen pages; keep-alive keeps this tab (and
        // the cubit above it) alive, so switching tabs doesn't reload or lose
        // the scroll position.
        with
        AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  /// Infinite scroll: next page when ~1.5 screens from the end.
  void _onScroll() {
    final position = _scroll.position;
    if (position.extentAfter < position.viewportDimension * 1.5) {
      context.read<BookingsCubit>().loadMore();
    }
  }

  /// `extra`: the detail shows this copy instantly, then refreshes. No
  /// refresh needed on return: a cancel there arrives via `changes`.
  void _open(Booking booking) =>
      context.push(Routes.bookingDetail(booking.id), extra: booking);

  @override
  Widget build(BuildContext context) {
    super.build(context); // required by AutomaticKeepAliveClientMixin
    final state = context.watch<BookingsCubit>().state;
    final cubit = context.read<BookingsCubit>();

    if (state.showLoading) {
      return const LoadingView(label: 'Loading bookings');
    }
    if (state.showError) {
      return ErrorView(
        title: 'Couldn’t load bookings',
        message: state.failure!.message,
        onRetry: cubit.refresh,
      );
    }
    if (state.showEmpty) {
      // Inside a scroll view so pull-to-refresh still works when empty.
      return RefreshIndicator(
        onRefresh: cubit.refresh,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: _Empty(tab: widget.tab),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: cubit.refresh,
          child: ListView.separated(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.m,
              AppSpacing.s,
              AppSpacing.m,
              AppSpacing.l,
            ),
            itemCount: state.items.length + 2, // +header +footer
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s),
            itemBuilder: (context, index) {
              if (index == 0) return _Header(state: state);
              if (index == state.items.length + 1) {
                return _Footer(state: state);
              }
              final booking = state.items[index - 1];
              return _BookingCard(
                booking: booking,
                onTap: () => _open(booking),
              );
            },
          ),
        ),
        // Background refresh over existing (e.g. cached) items.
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

/// Above the list: why the data may be old (refresh failed / from cache).
class _Header extends StatelessWidget {
  const _Header({required this.state});

  final BookingsState state;

  @override
  Widget build(BuildContext context) {
    if (state.failure != null) {
      return MessageBanner(
        'Couldn’t refresh: ${state.failure!.message} '
        'Pull down to try again.',
        isError: true,
      );
    }
    if (state.isShowingCache && !state.status.isLoading) {
      final time = DateFormat.jm().format(state.savedAt!.toLocal());
      return MessageBanner('Showing bookings saved at $time.');
    }
    return const SizedBox.shrink();
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.tab});

  final BookingsTab tab;

  @override
  Widget build(BuildContext context) => switch (tab) {
    BookingsTab.upcoming => EmptyView(
      icon: Icons.event_available,
      title: 'No upcoming bookings',
      message: 'Book a service and it will show up here.',
      action: FilledButton.tonal(
        onPressed: () => context.go(Routes.services),
        child: const Text('Browse services'),
      ),
    ),
    BookingsTab.completed => const EmptyView(
      icon: Icons.task_alt,
      title: 'No completed bookings yet',
    ),
    BookingsTab.cancelled => const EmptyView(
      icon: Icons.event_busy,
      title: 'No cancelled bookings',
    ),
  };
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, required this.onTap});

  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // UTC in the domain → device time for display.
    final when = DateFormat.MMMEd().add_jm().format(booking.startsAt.toLocal());

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      booking.serviceName,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s),
                  BookingStatusChip(booking.status),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                booking.providerName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Row(
                children: [
                  const Icon(Icons.schedule, size: 18),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(child: Text(when)),
                  Text(
                    Formatters.price(booking.priceCents),
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.state});

  final BookingsState state;

  @override
  Widget build(BuildContext context) {
    if (state.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.m),
        child: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Loading more'),
        ),
      );
    }
    if (state.loadMoreFailed) {
      return Center(
        child: TextButton.icon(
          onPressed: context.read<BookingsCubit>().loadMore,
          icon: const Icon(Icons.refresh),
          label: const Text('Couldn’t load more. Retry'),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
