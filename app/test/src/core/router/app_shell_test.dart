import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:serveeasy/src/app.dart';
import 'package:serveeasy/src/core/router/app_router.dart';
import 'package:serveeasy/src/features/auth/domain/entities/user.dart';
import 'package:serveeasy/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:serveeasy/src/features/auth/presentation/session/session_cubit.dart';

/// Minimal stand-in: these tests only need a signed-in session.
class _FakeAuthRepository implements AuthRepository {
  @override
  Stream<void> get sessionExpired => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _user = User(id: '1', name: 'Test', email: 't@test.dev');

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
    await tester.pumpWidget(
      ServeEasyApp(router: appRouter.router, session: session),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('phone width shows a bottom bar and switches tabs', (
    tester,
  ) async {
    await pumpApp(tester, const Size(390, 844)); // iPhone 17-ish

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Services — coming soon'), findsOneWidget);

    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();

    expect(find.text('My bookings — coming soon'), findsOneWidget);
  });

  testWidgets('iPad width shows a navigation rail', (tester) async {
    await pumpApp(tester, const Size(820, 1180)); // iPad Air portrait

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('tab keeps its pushed page when switching away and back', (
    tester,
  ) async {
    await pumpApp(tester, const Size(390, 844));

    await tester.tap(find.text('Open service 1'));
    await tester.pumpAndSettle();
    expect(find.text('Service 1 — coming soon'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Services'));
    await tester.pumpAndSettle();

    expect(find.text('Service 1 — coming soon'), findsOneWidget);
  });
}
