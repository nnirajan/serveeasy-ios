import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:serveeasy/src/core/connectivity/connectivity_cubit.dart';
import 'package:serveeasy/src/core/di/injector.dart';
import 'package:serveeasy/src/core/errors/app_failure.dart';
import 'package:serveeasy/src/core/errors/result.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking_status.dart';
import 'package:serveeasy/src/features/bookings/domain/repositories/bookings_repository.dart';
import 'package:serveeasy/src/features/bookings/presentation/list/bookings_cubit.dart';
// Prefixed: the screen shares its name with the domain's BookingsPage
// (one page of results).
import 'package:serveeasy/src/features/bookings/presentation/list/bookings_page.dart'
    as screen;

class _MockRepository extends Mock implements BookingsRepository {}

final _booking = Booking(
  id: 'bkg_1',
  serviceId: 'svc_2',
  serviceName: 'Deep house clean',
  providerName: 'Sparkle Cleaning Co',
  priceCents: 18950,
  startsAt: DateTime.utc(2026, 12, 4, 10),
  endsAt: DateTime.utc(2026, 12, 4, 14),
  status: BookingStatus.pending,
  updatedAt: DateTime.utc(2026, 12, 2, 9),
  timeline: const [],
);

const _emptyPage = BookingsPage(items: [], page: 1, hasMore: false);
final _dataPage = BookingsPage(items: [_booking], page: 1, hasMore: false);

void main() {
  late _MockRepository repository;

  setUpAll(() => registerFallbackValue(BookingsTab.upcoming));

  setUp(() {
    repository = _MockRepository();
    when(() => repository.changes).thenAnswer((_) => const Stream.empty());
    when(() => repository.resynced).thenAnswer((_) => const Stream.empty());
    // No saved copy: every state below comes from the "network".
    when(() => repository.cachedPage(any(), page: any(named: 'page')))
        .thenReturn(null);
  });

  void answerFetch(Future<Result<BookingsPage>> Function() answer) =>
      when(() => repository.fetchPage(any(), page: any(named: 'page')))
          .thenAnswer((_) => answer());

  Future<void> pumpBookings(WidgetTester tester) async {
    // iPhone size: the default 800-px test window would trigger the iPad
    // list-detail split (≥ 700).
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Never started → no platform calls; stays "online".
    final connectivity = ConnectivityCubit(
      connectivity: Connectivity(),
      pingServer: () async => true,
    );
    addTearDown(connectivity.close);

    // The page creates one cubit per tab from DI.
    getIt.registerFactoryParam<BookingsCubit, BookingsTab, void>(
      (tab, _) => BookingsCubit(
        repository: repository,
        tab: tab,
        connectivity: connectivity,
      ),
    );
    addTearDown(getIt.reset);

    final router = GoRouter(
      initialLocation: '/bookings',
      routes: [
        GoRoute(
          path: '/bookings',
          builder: (_, _) =>
              const screen.BookingsPage(tab: BookingsTab.upcoming),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      BlocProvider.value(
        value: connectivity,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
  }

  testWidgets('loading: spinner while the first page is on its way', (
    tester,
  ) async {
    final response = Completer<Result<BookingsPage>>();
    answerFetch(() => response.future);

    await pumpBookings(tester);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Deep house clean'), findsNothing);

    response.complete(const Ok(_emptyPage)); // finish cleanly
    await tester.pumpAndSettle();
  });

  testWidgets('empty: explains there are no bookings in this tab', (
    tester,
  ) async {
    answerFetch(() async => const Ok(_emptyPage));

    await pumpBookings(tester);
    await tester.pumpAndSettle();

    expect(find.text('No upcoming bookings'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('error: message + Retry, and Retry loads the data', (
    tester,
  ) async {
    answerFetch(() async => const Err(ServerFailure(statusCode: 500)));

    await pumpBookings(tester);
    await tester.pumpAndSettle();

    expect(find.text('Couldn’t load bookings'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    // The server is back: Retry shows the list.
    answerFetch(() async => Ok(_dataPage));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Couldn’t load bookings'), findsNothing);
    expect(find.text('Deep house clean'), findsOneWidget);
  });

  testWidgets('data: each booking shows service, provider, status, price', (
    tester,
  ) async {
    answerFetch(() async => Ok(_dataPage));

    await pumpBookings(tester);
    await tester.pumpAndSettle();

    expect(find.text('Deep house clean'), findsOneWidget);
    expect(find.text('Sparkle Cleaning Co'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text(r'$189.50'), findsOneWidget);
  });
}
