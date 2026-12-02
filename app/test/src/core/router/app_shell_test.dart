import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:serveeasy/src/app.dart';
import 'package:serveeasy/src/core/connectivity/connectivity_cubit.dart';
import 'package:serveeasy/src/core/di/injector.dart';
import 'package:serveeasy/src/core/errors/app_failure.dart';
import 'package:serveeasy/src/core/errors/result.dart';
import 'package:serveeasy/src/core/location/location_service.dart';
import 'package:serveeasy/src/core/router/app_router.dart';
import 'package:serveeasy/src/features/auth/domain/entities/user.dart';
import 'package:serveeasy/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:serveeasy/src/features/auth/presentation/session/session_cubit.dart';
import 'package:serveeasy/src/features/bookings/domain/entities/booking.dart';
import 'package:serveeasy/src/features/bookings/domain/repositories/bookings_repository.dart';
import 'package:serveeasy/src/features/bookings/presentation/list/bookings_cubit.dart';
import 'package:serveeasy/src/features/services/domain/entities/service.dart';
import 'package:serveeasy/src/features/services/domain/entities/service_provider.dart';
import 'package:serveeasy/src/features/services/domain/repositories/services_repository.dart';
import 'package:serveeasy/src/features/services/presentation/list/services_cubit.dart';
import 'package:serveeasy/src/features/services/presentation/widgets/service_card.dart';

/// Minimal stand-in: these tests only need a signed-in session.
class _FakeAuthRepository implements AuthRepository {
  @override
  Stream<void> get sessionExpired => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _user = User(id: '1', name: 'Test', email: 't@test.dev');

const _service = Service(
  id: 'svc_1',
  name: 'Deep house clean',
  description: 'desc',
  category: 'Cleaning',
  priceCents: 18950,
  duration: Duration(minutes: 240),
  isActive: true,
  provider: ServiceProvider(
    id: 'prv_1',
    name: 'Sparkle Cleaning Co',
    address: '1 George St',
    latitude: -33.86,
    longitude: 151.2,
  ),
);

/// Location is never used by these tests; denied keeps it inert.
class _FakeLocationService implements LocationService {
  @override
  Future<LocationAccess> access() async => LocationAccess.denied;

  @override
  Future<LocationAccess> requestAccess() async => LocationAccess.denied;

  @override
  Future<Result<GeoPoint>> currentLocation() async =>
      const Err(PermissionFailure('denied'));

  @override
  Future<void> openSettings() async {}

  @override
  Stream<GeoPoint> watch() => const Stream.empty();
}

/// Returns one page with one service; no network, no cache.
class _FakeServicesRepository implements ServicesRepository {
  @override
  ServicesPage? cachedPage(
    ServicesQuery query, {
    required int page,
    int pageSize = ServicesRepository.defaultPageSize,
  }) => null;

  @override
  Future<Result<ServicesPage>> fetchPage(
    ServicesQuery query, {
    required int page,
    int pageSize = ServicesRepository.defaultPageSize,
  }) async =>
      const Ok(ServicesPage(items: [_service], page: 1, hasMore: false));

  @override
  Future<Result<Service>> getService(String id) async => const Ok(_service);
}

/// Every tab is empty; only the list calls are used by these tests.
class _FakeBookingsRepository implements BookingsRepository {
  @override
  Stream<Booking> get changes => const Stream.empty();

  @override
  Stream<void> get resynced => const Stream.empty();

  @override
  BookingsPage? cachedPage(BookingsTab tab, {required int page}) => null;

  @override
  Future<Result<BookingsPage>> fetchPage(
    BookingsTab tab, {
    required int page,
  }) async => const Ok(BookingsPage(items: [], page: 1, hasMore: false));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> pumpApp(WidgetTester tester, Size size) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final session = SessionCubit(_FakeAuthRepository())..signedIn(_user);
    final appRouter = AppRouter(session: session);
    addTearDown(appRouter.dispose);
    addTearDown(session.close);
    // Never started → no platform calls; stays "online".
    final connectivity = ConnectivityCubit(
      connectivity: Connectivity(),
      pingServer: () async => true,
    );
    addTearDown(connectivity.close);
    // The Services tab builds its cubit from DI: register a fake-backed one.
    getIt
      ..registerSingleton<ServicesRepository>(_FakeServicesRepository())
      ..registerFactory<ServicesCubit>(
        () => ServicesCubit(
          repository: getIt(),
          location: _FakeLocationService(),
          connectivity: connectivity,
        ),
      )
      ..registerSingleton<BookingsRepository>(_FakeBookingsRepository())
      ..registerFactoryParam<BookingsCubit, BookingsTab, void>(
        (tab, _) => BookingsCubit(
          repository: getIt(),
          tab: tab,
          connectivity: connectivity,
        ),
      );
    addTearDown(getIt.reset);
    await tester.pumpWidget(
      ServeEasyApp(
        router: appRouter.router,
        session: session,
        connectivity: connectivity,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('phone width shows a bottom bar and switches tabs', (
    tester,
  ) async {
    await pumpApp(tester, const Size(390, 844)); // iPhone 17-ish

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(ServiceCard), findsOneWidget);

    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();

    expect(find.text('No upcoming bookings'), findsOneWidget);
  });

  testWidgets('iPad width shows a navigation rail', (tester) async {
    await pumpApp(tester, const Size(820, 1180)); // iPad Air portrait

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('detail page covers the tab bar; back brings it back', (
    tester,
  ) async {
    await pumpApp(tester, const Size(390, 844));

    await tester.tap(find.byType(ServiceCard));
    await tester.pumpAndSettle();
    expect(find.text('Book this service'), findsOneWidget);
    // Pushed on the root navigator, over the shell (hidesBottomBarWhenPushed).
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(ServiceCard), findsOneWidget);
  });
}
