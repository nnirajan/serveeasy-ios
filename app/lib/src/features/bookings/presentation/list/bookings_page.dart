import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/di/injector.dart';
import '../../../../core/formatting/formatters.dart';
import '../../../../core/presentation/text_scale.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/message_banner.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../../core/widgets/state_views.dart';
import '../../domain/entities/booking.dart';
import '../../domain/repositories/bookings_repository.dart';
import '../detail/booking_detail_cubit.dart';
import '../detail/booking_detail_page.dart';
import '../widgets/booking_status_chip.dart';
import 'bookings_cubit.dart';

/// "My bookings": Upcoming / Completed / Cancelled tabs.
///
/// The selected tab lives in the URL (`/bookings?tab=cancelled`), so it is
/// the single source of truth both ways:
/// - URL → tab: another screen can open a specific tab (after booking:
///   Upcoming), and so can a deep link;
/// - tab → URL: tapping/swiping a tab updates the URL, so coming back from
///   a detail (which returns to this URL) keeps the tab the user chose.
class BookingsPage extends StatefulWidget {
  const BookingsPage({required this.tab, super.key});

  /// From the route's `?tab=` (Upcoming when missing or unknown).
  final BookingsTab tab;

  static String _title(BookingsTab tab) => switch (tab) {
    BookingsTab.upcoming => 'Upcoming',
    BookingsTab.completed => 'Completed',
    BookingsTab.cancelled => 'Cancelled',
  };

  @override
  State<BookingsPage> createState() => _BookingsPageState();
}

class _BookingsPageState extends State<BookingsPage>
        // Provides the "ticker" (frame callback) that drives the tab animation.
        with
        SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: BookingsTab.values.length,
    initialIndex: widget.tab.index,
    vsync: this,
  )..addListener(_onTabChanged);

  /// User tapped or swiped to another tab → write it into the URL.
  /// `go` to the same route only changes the query: the page (and its tab
  /// cubits) stay alive.
  void _onTabChanged() {
    final selected = BookingsTab.values[_tabs.index];
    if (selected != widget.tab) context.go(Routes.bookingsTab(selected.name));
    // iPad: the pane must belong to the list on screen, so a booking from
    // the previous tab doesn't linger next to another tab's list.
    if (_selected != null && !selected.contains(_selected!.status)) {
      setState(() => _selected = null);
    }
  }

  /// The URL changed (e.g. the booking flow opened `?tab=upcoming`) →
  /// animate to that tab. When the change came from [_onTabChanged], the
  /// controller is already there and nothing happens.
  @override
  void didUpdateWidget(BookingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_tabs.index != widget.tab.index) _tabs.animateTo(widget.tab.index);
  }

  @override
  void dispose() {
    _tabs
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  /// iPad (screen ≥ 700 pt, the same rule as the navigation rail): list and
  /// detail side by side, like UISplitViewController. Updated on every
  /// layout, so rotating or resizing (Split View / Slide Over) switches
  /// mode live.
  bool _isWide = false;

  /// The booking shown in the detail pane (wide only).
  Booking? _selected;

  /// A booking was tapped. Wide → show it in the pane. Narrow → push the
  /// full-screen detail over the tab bar (DECISIONS #48).
  void _open(Booking booking) {
    if (_isWide) {
      setState(() => _selected = booking);
    } else {
      // `extra`: the detail shows this copy instantly, then refreshes.
      context.push(Routes.bookingDetail(booking.id), extra: booking);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Screen width, not this page's: the rail already takes ~80 pt, and
        // iPad mini portrait (744 pt) must still split.
        _isWide = Breakpoints.isWide(MediaQuery.sizeOf(context).width);
        if (!_isWide) return _list();
        return Row(
          children: [
            // List ~45% (340–440 pt: wide enough for the three tab
            // labels at default text size), detail gets the rest.
            SizedBox(
              width: (constraints.maxWidth * 0.45).clamp(340, 440),
              child: _list(),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _detailPane()),
          ],
        );
      },
    );
  }

  Widget _detailPane() {
    final selected = _selected;
    if (selected == null) {
      return const Scaffold(
        body: EmptyView(
          title: 'Select a booking',
          message: 'Its details and status timeline appear here.',
          icon: Icons.event_note_outlined,
        ),
      );
    }
    // `key`: a different booking → a fresh cubit (and fresh load), not the
    // previous booking's state. Same cubit + page as the full-screen route.
    return BlocProvider(
      key: ValueKey(selected.id),
      create: (_) => BookingDetailCubit(
        repository: getIt(),
        bookingId: selected.id,
        initial: selected,
      )..load(),
      // ✕ empties the pane back to "Select a booking".
      child: BookingDetailPage(onClose: () => setState(() => _selected = null)),
    );
  }

  Widget _list() {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My bookings'),
        bottom: TabBar(
          controller: _tabs,
          // Large text: labels keep their full width and the bar scrolls,
          // instead of three clipped labels ("Upco", "Com", "Canc").
          isScrollable: context.usesLargeText,
          tabAlignment: context.usesLargeText ? TabAlignment.start : null,
          tabs: [
            for (final tab in BookingsTab.values)
              Tab(
                // The bar is a fixed 46 pt tall. Like iOS's own tab and
                // navigation bars, its labels are capped (here at 1.5×) so
                // they never get clipped; all content text scales fully.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.5,
                  child: Text(BookingsPage._title(tab)),
                ),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                for (final tab in BookingsTab.values)
                  // One cubit per tab, created when the tab is first shown.
                  BlocProvider(
                    create: (_) => getIt<BookingsCubit>(param1: tab)..load(),
                    child: _TabList(
                      tab: tab,
                      selectedId: _isWide ? _selected?.id : null,
                      onOpen: _open,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One tab's list with all its states.
class _TabList extends StatefulWidget {
  const _TabList({required this.tab, required this.onOpen, this.selectedId});

  final BookingsTab tab;

  /// The page decides: push (iPhone) or show in the pane (iPad).
  final ValueChanged<Booking> onOpen;

  /// Highlighted row while its detail is in the pane (iPad).
  final String? selectedId;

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
                selected: booking.id == widget.selectedId,
                onTap: () => widget.onOpen(booking),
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
  const _BookingCard({
    required this.booking,
    required this.onTap,
    this.selected = false,
  });

  final Booking booking;
  final VoidCallback onTap;

  /// Shown in the iPad detail pane → tinted, and announced by VoiceOver.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // UTC in the domain → device time for display.
    final when = DateFormat.MMMEd().add_jm().format(booking.startsAt.toLocal());
    // Accessibility text sizes: chip under the title, price on its own
    // line, so no text is squeezed into a narrow column.
    final isLargeText = context.usesLargeText;
    final title = Text(booking.serviceName, style: theme.textTheme.titleMedium);
    final price = Text(
      Formatters.price(booking.priceCents),
      style: theme.textTheme.titleSmall,
    );

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: selected ? theme.colorScheme.secondaryContainer : null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isLargeText) ...[
                title,
                const SizedBox(height: AppSpacing.xs),
                BookingStatusChip(booking.status),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: title),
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
                  if (!isLargeText) price,
                ],
              ),
              if (isLargeText) ...[
                const SizedBox(height: AppSpacing.xs),
                price,
              ],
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
