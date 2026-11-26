import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:paraphrase_me/core/network/api_client.dart';
import 'package:paraphrase_me/core/network/auth_token_holder.dart';
import 'package:paraphrase_me/features/auth/data/auth_repository.dart';
import 'package:paraphrase_me/features/auth/data/auth_token_storage.dart';
import 'package:paraphrase_me/features/auth/presentation/state/auth_controller.dart';

import 'helpers.dart';

http.Response jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: <String, String>{'content-type': 'application/json'},
);

void main() {
  test('restores a stored session with the saved token', () async {
    final storage = InMemoryAuthTokenStorage();
    await storage.writeToken('stored-token');
    final holder = AuthTokenHolder();
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/me');
      expect(request.headers['Authorization'], 'Bearer stored-token');
      return jsonResponse(<String, dynamic>{
        'id': 'user-7',
        'email': 'student@example.com',
        'created_at': '2026-01-01T00:00:00Z',
      }, 200);
    });
    final controller = AuthController(
      repository: RemoteAuthRepository(
        client: ApiClient(
          client: client,
          tokenProvider: () => holder.token,
          onUnauthorized: holder.handleUnauthorized,
        ),
      ),
      storage: storage,
      tokenHolder: holder,
    );
    addTearDown(controller.dispose);

    await controller.restoreSession();

    expect(controller.status, AuthStatus.authenticated);
    expect(controller.isAuthenticated, isTrue);
    expect(controller.userId, 'user-7');
    expect(controller.email, 'student@example.com');
    expect(controller.token, 'stored-token');
    expect(holder.token, 'stored-token');
  });

  test('an expired token is cleared on a 401 response', () async {
    final storage = InMemoryAuthTokenStorage();
    await storage.writeToken('expired-token');
    final holder = AuthTokenHolder();
    final client = MockClient(
      (request) async {
        expect(request.headers['Authorization'], 'Bearer expired-token');
        return jsonResponse(<String, dynamic>{
          'error': <String, dynamic>{'message': 'Token expired'},
        }, 401);
      },
    ); // MockClient simulates a 401 Unauthorized response for the expireed token, triggering the controller.
    final controller = AuthController(
      repository: RemoteAuthRepository(
        client: ApiClient(
          client: client,
          tokenProvider: () => holder.token,
          onUnauthorized: holder.handleUnauthorized,
        ),
      ),
      storage: storage,
      tokenHolder: holder,
    );
    addTearDown(controller.dispose);

    await controller.restoreSession();

    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.token, isNull);
    expect(holder.token, isNull);
    expect(await storage.readToken(), isNull);
    expect(controller.error, contains('session expired'));
  }); //test

  test('login stores the token and logout clears it', () async {
    final storage = InMemoryAuthTokenStorage();
    final holder = AuthTokenHolder();
    final repository = FakeAuthRepository(
      session: sampleSession(token: 'login-token'),
    );
    final controller = AuthController(
      repository: repository,
      storage: storage,
      tokenHolder: holder,
    ); // The controller uses the fake repository to stimulate a successful login and lgout, veryfying that the token is stored and cleared correctly.
    addTearDown(controller.dispose);

    final signedIn = await controller.login(
      email: 'student@example.com',
      password: 'password123',
    ); // The controller uses the fake repo to stimulate successful login and logout

    expect(signedIn, isTrue);
    expect(controller.status, AuthStatus.authenticated);
    expect(controller.token, 'login-token');
    expect(holder.token, 'login-token');
    expect(await storage.readToken(), 'login-token');

    await controller.logout();

    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.token, isNull);
    expect(holder.token, isNull);
    expect(await storage.readToken(), isNull);
    expect(repository.logoutCalls, 1);
  }); //test

  test('account deletion clears the session', () async {
    final repository = FakeAuthRepository();
    final controller = AuthController(
      repository: repository,
      storage: InMemoryAuthTokenStorage(),
    );
    addTearDown(controller.dispose);
    await controller.register(
      email: 'student@example.com',
      password: 'password123',
    ); // The controller uses the fake repo to stimulate successful acc deletion

    final deleted = await controller.deleteAccount();

    expect(deleted, isTrue);
    expect(repository.deleteCalls, 1);
    expect(controller.status, AuthStatus.unauthenticated);
    expect(controller.token, isNull);
  }); //test
}
