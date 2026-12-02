import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/connectivity/connectivity_cubit.dart';
import '../../../../core/formatting/formatters.dart';
import '../../../../core/presentation/load_status.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/message_banner.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../services/domain/entities/service.dart';
import '../../domain/entities/slot.dart';
import '../../domain/repositories/bookings_repository.dart';
import 'create_booking_cubit.dart';

/// Pick date → slot → notes → confirm. The cubit is provided by the route.
///
/// Stateful only to own the notes [TextEditingController] (typing never
/// goes through the cubit, so keystrokes don't rebuild the slot grid).
class CreateBookingPage extends StatefulWidget {
  const CreateBookingPage({required this.service, this.onBooked, super.key});

  /// From the detail screen: name, provider and price for the summary.
  final Service service;

  /// After the server created the booking (the route uses it to ask for
  /// notification permission at this moment).
  final VoidCallback? onBooked;

  @override
  State<CreateBookingPage> createState() => _CreateBookingPageState();
}

class _CreateBookingPageState extends State<CreateBookingPage> {
  final _notes = TextEditingController();

  static const _maxNotes = 500; // same limit as the server

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _confirm() {
    FocusScope.of(context).unfocus();
    context.read<CreateBookingCubit>().submit(notes: _notes.text);
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<CreateBookingCubit, CreateBookingState>(
      // Fires once, when the server has created the booking.
      listenWhen: (previous, current) =>
          previous.booking == null && current.booking != null,
      listener: (context, state) {
        final booking = state.booking!;
        // 1. `go` to My bookings on Upcoming (where a new booking lives).
        //    `go` replaces the stack: the finished form is gone, so Back
        //    never returns to it.
        // 2. `push` the new booking's detail on top. Back from it lands on
        //    the Upcoming tab, showing the new booking.
        GoRouter.of(context)
          ..go(Routes.bookingsTab(BookingsTab.upcoming.name))
          ..push(Routes.bookingDetail(booking.id), extra: booking);
        widget.onBooked?.call();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Book a time')),
        body: Column(
          children: [
            const OfflineBanner(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.m),
                children: [
                  _Summary(service: widget.service),
                  const SizedBox(height: AppSpacing.l),
                  const _SectionTitle('Date'),
                  const _DateStrip(),
                  const SizedBox(height: AppSpacing.l),
                  const _SectionTitle('Time'),
                  const _SlotsSection(),
                  const SizedBox(height: AppSpacing.l),
                  const _SectionTitle('Notes (optional)'),
                  TextField(
                    controller: _notes,
                    maxLength: _maxNotes,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Anything the provider should know?',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _ConfirmBar(onConfirm: _confirm),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.service});

  final Service service;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(service.name, style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${service.provider.name} · ${Formatters.duration(service.duration)}'
          ' · ${Formatters.price(service.priceCents)}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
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

/// Horizontal strip of the next 14 days.
class _DateStrip extends StatelessWidget {
  const _DateStrip();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CreateBookingCubit>();
    final selected = context.select(
      (CreateBookingCubit cubit) => cubit.state.date,
    );
    final days = cubit.selectableDays;

    return SizedBox(
      // Grows with Dynamic Type instead of clipping the two text lines.
      height: 72 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
        itemBuilder: (context, index) {
          final day = days[index];
          return ChoiceChip(
            selected: day == selected,
            onSelected: (_) => cubit.selectDate(day),
            label: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(index == 0 ? 'Today' : DateFormat.E().format(day)),
                Text(DateFormat.MMMd().format(day)),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The selected day's slots: loading / error + retry / empty / grid.
class _SlotsSection extends StatelessWidget {
  const _SlotsSection();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CreateBookingCubit>().state;
    final cubit = context.read<CreateBookingCubit>();

    return switch (state.slotsStatus) {
      LoadStatus.initial || LoadStatus.loading => const SizedBox(
        height: 120,
        child: LoadingView(label: 'Loading times'),
      ),
      LoadStatus.failure => ErrorView(
        title: 'Couldn’t load times',
        message: state.slotsFailure?.message ?? 'Something went wrong.',
        onRetry: cubit.loadSlots,
      ),
      LoadStatus.success when state.slots.isEmpty => const EmptyView(
        title: 'No times this day',
        message: 'Try another date.',
        icon: Icons.event_busy,
      ),
      LoadStatus.success => Wrap(
        spacing: AppSpacing.s,
        runSpacing: AppSpacing.s,
        children: [
          for (final slot in state.slots)
            _SlotChip(
              slot: slot,
              selected: slot == state.selectedSlot,
              onSelected: cubit.selectSlot,
            ),
        ],
      ),
    };
  }
}

class _SlotChip extends StatelessWidget {
  const _SlotChip({
    required this.slot,
    required this.selected,
    required this.onSelected,
  });

  final Slot slot;
  final bool selected;
  final ValueChanged<Slot> onSelected;

  @override
  Widget build(BuildContext context) {
    // Stored in UTC, shown in the device's time (Slot doc).
    final time = DateFormat.jm().format(slot.startsAt.toLocal());
    final bookable = slot.isBookableAt(DateTime.now().toUtc());

    return Semantics(
      label: bookable ? null : '$time, unavailable',
      excludeSemantics: !bookable,
      child: ChoiceChip(
        label: Text(time),
        selected: selected,
        // null onSelected = disabled chip (greyed out, not tappable).
        onSelected: bookable ? (_) => onSelected(slot) : null,
      ),
    );
  }
}

/// Sticky bottom: server error (incl. 409), offline hint, confirm button.
class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({required this.onConfirm});

  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CreateBookingCubit>().state;
    final online = context.select((ConnectivityCubit cubit) => cubit.state);
    final submitting = state.submitStatus.isLoading;
    final failure = state.submitFailure;

    // Brief: offline → block server actions. Also needs a chosen slot.
    final enabled = online && state.canSubmit;
    final hint = !online
        ? 'You’re offline. Connect to book.'
        : state.selectedSlot == null
        ? 'Pick a time to continue.'
        : null;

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
            FilledButton(
              onPressed: enabled ? onConfirm : null,
              child: submitting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Booking',
                      ),
                    )
                  : const Text('Confirm booking'),
            ),
            if (hint != null && !submitting) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
