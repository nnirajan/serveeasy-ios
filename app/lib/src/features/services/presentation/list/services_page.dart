import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/state_views.dart';
import '../widgets/filter_sheet.dart';
import '../widgets/service_card.dart';
import 'services_cubit.dart';

class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key});

  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

/// Stateful for the controllers it owns (search text, scroll position).
class _ServicesPageState extends State<ServicesPage> {
  final _search = TextEditingController();
  final _scroll = ScrollController();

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
    _search.dispose();
    super.dispose();
  }

  /// Infinite scroll: ask for the next page when ~1.5 screens from the end,
  /// so it's usually loaded before the user reaches the bottom.
  void _onScroll() {
    final position = _scroll.position;
    if (position.extentAfter < position.viewportDimension * 1.5) {
      context.read<ServicesCubit>().loadMore();
    }
  }

  Future<void> _openFilters() async {
    final cubit = context.read<ServicesCubit>();
    final query = cubit.state.query;
    final filters = await FilterSheet.show(
      context,
      initial: (
        category: query.category,
        minPriceCents: query.minPriceCents,
        maxPriceCents: query.maxPriceCents,
      ),
    );
    if (filters == null) return; // dismissed: change nothing
    cubit.applyFilters(
      category: filters.category,
      minPriceCents: filters.minPriceCents,
      maxPriceCents: filters.maxPriceCents,
    );
  }

  void _clearSearch() {
    _search.clear();
    context.read<ServicesCubit>().searchChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Services'),
        actions: [
          // Rebuild only when "filters active" flips (for the dot).
          BlocSelector<ServicesCubit, ServicesState, bool>(
            selector: (state) => state.query.hasFilters,
            builder: (context, hasFilters) => IconButton(
              tooltip: hasFilters ? 'Filters, active' : 'Filters',
              icon: Badge(
                isLabelVisible: hasFilters, // small dot when active
                child: const Icon(Icons.tune),
              ),
              onPressed: _openFilters,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.m,
              AppSpacing.s,
              AppSpacing.m,
              AppSpacing.s,
            ),
            child: _SearchField(
              controller: _search,
              onChanged: context.read<ServicesCubit>().searchChanged,
              onClear: _clearSearch,
            ),
          ),
          const _SortRow(),
          Expanded(
            child: BlocConsumer<ServicesCubit, ServicesState>(
              // Errors while items are already shown → snackbar. Offline is
              // already explained by the offline banner, so skip that one.
              listenWhen: (previous, current) =>
                  current.failure != previous.failure &&
                  current.failure != null &&
                  current.items.isNotEmpty &&
                  current.failure is! NetworkFailure,
              listener: (context, state) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(content: Text(state.failure!.message)),
                  );
              },
              builder: (context, state) => _body(context, state),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, ServicesState state) {
    final cubit = context.read<ServicesCubit>();

    if (state.items.isEmpty) {
      if (state.failure != null) {
        return ErrorView(message: state.failure!.message, onRetry: cubit.load);
      }
      if (state.status.isLoading || state.page == 0) {
        return const LoadingView(label: 'Loading services');
      }
      final filtered = state.query.search.isNotEmpty || state.query.hasFilters;
      return EmptyView(
        icon: Icons.search_off,
        title: filtered ? 'No services match' : 'No services yet',
        message: filtered ? 'Try a different search or filters.' : null,
        action: filtered
            ? OutlinedButton(
                onPressed: () {
                  _search.clear();
                  cubit
                    ..searchChanged('')
                    ..clearFilters();
                },
                child: const Text('Clear search and filters'),
              )
            : null,
      );
    }

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: cubit.refresh,
          child: ListView.separated(
            controller: _scroll,
            // Pull-to-refresh works even when the list is shorter than the
            // screen.
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.m,
              AppSpacing.xs,
              AppSpacing.m,
              AppSpacing.l,
            ),
            // Built lazily: only visible rows exist (brief: lazy lists).
            itemCount: state.items.length + 1, // +1 = footer
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s),
            itemBuilder: (context, index) {
              if (index == state.items.length) return _Footer(state: state);
              final service = state.items[index];
              return ServiceCard(
                service: service,
                // `extra`: hand over the service so detail shows instantly.
                onTap: () => context.push(
                  Routes.serviceDetail(service.id),
                  extra: service,
                ),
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

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      autocorrect: false,
      decoration: InputDecoration(
        hintText: 'Search services',
        prefixIcon: const Icon(Icons.search),
        // Rebuilds only the clear button as the text changes.
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close),
                  onPressed: onClear,
                ),
        ),
      ),
    );
  }
}

/// Last row: loading more / load-more error / nothing.
class _Footer extends StatelessWidget {
  const _Footer({required this.state});

  final ServicesState state;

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
          onPressed: context.read<ServicesCubit>().loadMore,
          icon: const Icon(Icons.refresh),
          label: const Text("Couldn't load more. Retry"),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// "Nearest first" chip. Shows a spinner while getting a position, and a
/// snackbar (with "Settings" when that can help) if location isn't allowed.
class _SortRow extends StatelessWidget {
  const _SortRow();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ServicesCubit>();
    return BlocConsumer<ServicesCubit, ServicesState>(
      listenWhen: (previous, current) =>
          current.locationFailure != previous.locationFailure &&
          current.locationFailure != null,
      listener: (context, state) {
        final failure = state.locationFailure!;
        // Restricted (parental controls / MDM): Settings can't fix it.
        final canFixInSettings =
            failure is PermissionFailure && !failure.isRestricted;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(failure.message),
              action: canFixInSettings
                  ? SnackBarAction(
                      label: 'Settings',
                      onPressed: cubit.openLocationSettings,
                    )
                  : null,
            ),
          );
      },
      // Rebuild only for what the chip shows, not on every list change.
      buildWhen: (previous, current) =>
          previous.sortsByDistance != current.sortsByDistance ||
          previous.isLocating != current.isLocating,
      builder: (context, state) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.m,
          0,
          AppSpacing.m,
          AppSpacing.s,
        ),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilterChip(
            label: const Text('Nearest first'),
            avatar: state.isLocating
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.near_me_outlined, size: 18),
            showCheckmark: false,
            selected: state.sortsByDistance,
            tooltip: 'Sort services by distance from you',
            // Disabled while locating, so taps can't stack up.
            onSelected: state.isLocating
                ? null
                : (selected) => cubit.setSortByDistance(enabled: selected),
          ),
        ),
      ),
    );
  }
}
