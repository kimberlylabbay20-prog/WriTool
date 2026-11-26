import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:paraphrase_me/core/error/failure.dart';
import 'package:paraphrase_me/core/network/api_client.dart';
import 'package:paraphrase_me/core/network/auth_token_holder.dart';
import 'package:paraphrase_me/features/auth/data/auth_repository.dart';

http.Response jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: <String, String>{'content-type': 'application/json'},
);

Map<String, dynamic> sessionPayload() => <String, dynamic>{
  'access_token': 'fresh-token',
  'token_type': 'bearer',
  'expires_at': '2026-12-01T00:00:00Z',
  'user': <String, dynamic>{
    'id': 'user-42',
    'email': 'student@example.com',
    'created_at': '2026-01-01T00:00:00Z',
  },
};

void main() {
  test('registration sends credentials and decodes the created session', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/auth/register');
      expect(request.headers['Authorization'], isNull);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(
        body,
        <String, dynamic>{
          'email': 'student@example.com',
          'password': 'password123',
        },
      ); // The test verifies that the rehistration request is sent correctly and decoded into a session object.
      return jsonResponse(sessionPayload(), 201);
    });
    final repository = RemoteAuthRepository(client: ApiClient(client: client));

    final session = await repository.register(
      email: 'student@example.com',
      password: 'password123',
    ); // The test verifies that the registration request is sent correctly and decoded into a session object.

    expect(session.token, 'fresh-token');
    expect(session.tokenType, 'bearer');
    expect(session.expiresAt, DateTime.parse('2026-12-01T00:00:00Z'));
    expect(session.user.id, 'user-42');
    expect(session.user.email, 'student@example.com');
    expect(session.user.createdAt, DateTime.parse('2026-01-01T00:00:00Z'));
  }); //test

  test('login surfaces invalid credential errors', () async {
    final client = MockClient(
      (request) async {
        expect(request.url.path, '/api/v1/auth/login');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['password'], 'wrong-password');
        return jsonResponse(<String, dynamic>{
          'error': <String, dynamic>{
            'code': 'INVALID_CREDENTIALS',
            'message': 'Invalid email or password.',
          },
        }, 401);
      },
    ); //The test verifies that the login request surfaces invalid credential errors correctly.
    final repository = RemoteAuthRepository(client: ApiClient(client: client));

    expect(
      () => repository.login(
        email: 'student@example.com',
        password: 'wrong-password',
      ),
      throwsA(
        isA<ServerFailure>()
            .having(
              (failure) => failure.message,
              'message',
              'Invalid email or password.',
            )
            .having((failure) => failure.statusCode, 'statusCode', 401),
      ), //the test verifies that the login request surfaces invalid credential errors correctly.
    );
  });

  test('logout and account deletion use the authenticated endpoints', () async {
    final paths = <String>[];
    final holder = AuthTokenHolder()..setToken('active-token');
    final client = MockClient((request) async {
      paths.add('${request.method} ${request.url.path}');
      expect(request.headers['Authorization'], 'Bearer active-token');
      return http.Response('', 204);
    });
    final repository = RemoteAuthRepository(
      client: ApiClient(client: client, tokenProvider: () => holder.token),
    );

    await repository.logout();
    await repository.deleteAccount();

    expect(paths, <String>['POST /api/v1/auth/logout', 'DELETE /api/v1/me']);
  }); //test
}
