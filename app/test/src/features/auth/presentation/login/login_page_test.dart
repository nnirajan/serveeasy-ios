import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:serveeasy/src/core/errors/app_failure.dart';
import 'package:serveeasy/src/core/errors/result.dart';
import 'package:serveeasy/src/features/auth/domain/entities/user.dart';
import 'package:serveeasy/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:serveeasy/src/features/auth/presentation/login/login_cubit.dart';
import 'package:serveeasy/src/features/auth/presentation/login/login_page.dart';
import 'package:serveeasy/src/features/auth/presentation/session/session_cubit.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockAuthRepository repository;

  setUp(() {
    repository = _MockAuthRepository();
    when(() => repository.sessionExpired)
        .thenAnswer((_) => const Stream.empty());
    // Valid submits reach the server; answer "wrong password" so the test
    // stays on the login screen.
    when(
      () => repository.login(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => const Err<User>(UnauthorizedFailure()));
  });

  Future<void> pumpLogin(WidgetTester tester) async {
    // The layout asks GoRouter whether it can pop (back arrow or not), so
    // the page needs a router: one route is enough.
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => MultiBlocProvider(
            providers: [
              BlocProvider(create: (_) => SessionCubit(repository)),
              BlocProvider(create: (_) => LoginCubit(repository)),
            ],
            child: const LoginPage(),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> tapLogIn(WidgetTester tester) async {
    await tester.tap(find.text('Log in'));
    await tester.pump();
  }

  void expectNoLogin() => verifyNever(
    () => repository.login(
      email: any(named: 'email'),
      password: any(named: 'password'),
    ),
  );

  testWidgets('empty form: both fields explain what is missing', (
    tester,
  ) async {
    await pumpLogin(tester);

    await tapLogIn(tester);

    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expectNoLogin();
  });

  testWidgets('bad email and short password: specific messages, no request', (
    tester,
  ) async {
    await pumpLogin(tester);
    await tester.enterText(field('Email'), 'not-an-email');
    await tester.enterText(field('Password'), 'short');

    await tapLogIn(tester);

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(
      find.text('Password must be at least 8 characters.'),
      findsOneWidget,
    );
    expectNoLogin();
  });

  testWidgets('after a failed submit, an error clears as soon as it is fixed', (
    tester,
  ) async {
    await pumpLogin(tester);
    await tapLogIn(tester);
    expect(find.text('Enter your email.'), findsOneWidget);

    // Live validation is on now (DECISIONS #41): no need to tap again.
    await tester.enterText(field('Email'), 'demo@serveeasy.app');
    await tester.pump();

    expect(find.text('Enter your email.'), findsNothing);
    expect(find.text('Enter your password.'), findsOneWidget);
  });

  testWidgets('a valid form is sent to the server once', (tester) async {
    await pumpLogin(tester);
    await tester.enterText(field('Email'), 'demo@serveeasy.app');
    await tester.enterText(field('Password'), 'password123');

    await tapLogIn(tester);
    await tester.pumpAndSettle();

    verify(
      () => repository.login(
        email: 'demo@serveeasy.app',
        password: 'password123',
      ),
    ).called(1);
    expect(find.text('Enter a valid email address.'), findsNothing);
  });
}
