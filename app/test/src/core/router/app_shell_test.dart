import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:serveeasy/src/app.dart';
import 'package:serveeasy/src/core/router/app_router.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, Size size) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final appRouter = AppRouter();
    addTearDown(appRouter.router.dispose);
    await tester.pumpWidget(ServeEasyApp(router: appRouter.router));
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
