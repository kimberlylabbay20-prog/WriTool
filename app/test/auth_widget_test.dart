import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:paraphrase_me/app.dart';
import 'package:paraphrase_me/core/constants/app_modules.dart';
import 'package:paraphrase_me/core/error/failure.dart';
import 'package:paraphrase_me/features/auth/data/auth_repository.dart';
import 'package:paraphrase_me/features/auth/data/auth_token_storage.dart';
import 'package:paraphrase_me/features/auth/presentation/auth_page.dart';
import 'package:paraphrase_me/features/auth/presentation/state/auth_controller.dart';
import 'package:paraphrase_me/shared/layouts/app_shell.dart';

import 'helpers.dart';

Future<void> goToModule(WidgetTester tester, AppModule module) async {
  final finder = find.byType(NavigationRail).evaluate().isNotEmpty
      ? find.byType(NavigationRail)
      : find.byType(NavigationBar);
  await tester.tap(
    find.descendant(of: finder, matching: find.text(module.label)),
  );
  await tester.pumpAndSettle();
}

Widget authApp({
  required AuthRepository repository,
  required AuthTokenStorage storage,
  GuestSessionStorage? guestStorage,
}) {
  return ParaphraseMeApp(
    authRepository: repository,
    tokenStorage: storage,
    guestStorage: guestStorage ?? InMemoryGuestSessionStorage(),
    historyRepository: FakeHistoryRepository(),
    preferencesRepository: FakePreferencesRepository(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('registration stores the token and opens the app',
      (WidgetTester tester) async {
    final repository = FakeAuthRepository(
      session: sampleSession(token: 'registered-token'),
    );
    final storage = InMemoryAuthTokenStorage();
    await tester.pumpWidget(authApp(repository: repository, storage: storage));
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('auth-register-button')));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('auth-email-field')),
      'student@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password-field')),
      'password123',
    );
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    expect(await storage.readToken(), 'registered-token');
    expect(repository.lastEmail, 'student@example.com');
    expect(repository.lastPassword, 'password123');
  });

  testWidgets('guest access opens the app without an account token',
      (WidgetTester tester) async {
    final storage = InMemoryAuthTokenStorage();
    final guestStorage = InMemoryGuestSessionStorage();
    await tester.pumpWidget(authApp(
      repository: FakeAuthRepository(),
      storage: storage,
      guestStorage: guestStorage,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('auth-guest-button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('auth-guest-button')));
    await tester.pumpAndSettle();

    final auth = tester.element(find.byType(AppShell)).read<AuthController>();
    expect(find.byType(AppShell), findsOneWidget);
    expect(auth.isGuest, isTrue);
    expect(await storage.readToken(), isNull);
    expect(await guestStorage.readId(), isNotNull);
  });

  testWidgets('invalid credentials are shown on the sign in page',
      (WidgetTester tester) async {
    final repository = FakeAuthRepository(
      failure: const ServerFailure(
        'Invalid email or password.',
        statusCode: 401,
      ),
    );
    await tester.pumpWidget(
      authApp(repository: repository, storage: InMemoryAuthTokenStorage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-sign-in-button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('auth-email-field')),
      'student@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password-field')),
      'wrong-password',
    );
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsOneWidget);
    expect(find.byKey(const Key('auth-error')), findsOneWidget);
    expect(find.text('Invalid email or password.'), findsOneWidget);
  });

  testWidgets('unreachable server shows a useful registration message',
      (WidgetTester tester) async {
    final repository = FakeAuthRepository(
      failure: const NetworkFailure(
        'Unable to reach the server. Check your connection and try again.',
      ),
    );
    await tester.pumpWidget(
      authApp(repository: repository, storage: InMemoryAuthTokenStorage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-register-button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('auth-email-field')),
      'student@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password-field')),
      'password123',
    );
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsOneWidget);
    expect(
      find.text(
        'Unable to reach the server. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('host lookup'), findsNothing);
  });

  testWidgets('account section logs out', (WidgetTester tester) async {
    final auth = FakeAuthController();
    await tester.pumpWidget(authenticatedApp(auth: auth));
    await tester.pumpAndSettle();
    await goToModule(tester, AppModule.settings);

    expect(
      find.descendant(
        of: find.byKey(const Key('account-email')),
        matching: find.text('student@example.com'),
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const Key('logout-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('logout-button')));
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsOneWidget);
    expect(auth.logoutCalls, 1);
  });

  testWidgets('account section deletes the account after confirmation',
      (WidgetTester tester) async {
    final auth = FakeAuthController();
    await tester.pumpWidget(authenticatedApp(auth: auth));
    await tester.pumpAndSettle();
    await goToModule(tester, AppModule.settings);

    await tester.ensureVisible(find.byKey(const Key('delete-account-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-account-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete account'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsOneWidget);
    expect(auth.deleteCalls, 1);
  });

  testWidgets('unauthenticated bootstrap restores from injected storage',
      (WidgetTester tester) async {
    final storage = InMemoryAuthTokenStorage();
    await storage.writeToken('restored-token');
    final repository = FakeAuthRepository();
    await tester.pumpWidget(authApp(repository: repository, storage: storage));
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    expect(
      tester.element(find.byType(AppShell)).read<AuthController>().token,
      'restored-token',
    );
  });
}
