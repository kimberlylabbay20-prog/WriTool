import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:paraphrase_me/core/error/failure.dart';
import 'package:paraphrase_me/core/network/api_client.dart';
import 'package:paraphrase_me/core/network/auth_token_holder.dart';

void main() {
  test('sends each user only their own bearer token', () async {
    Future<http.Response> respond(http.Request request) async {
      expect(request.url.path, '/api/v1/me');
      final expected = request.url.queryParameters['user'] == 'a'
          ? 'Bearer token-a'
          : 'Bearer token-b';
      expect(request.headers['Authorization'], expected);
      return http.Response('{}', 200);
    }

    final holderA = AuthTokenHolder()..setToken('token-a');
    final holderB = AuthTokenHolder()..setToken('token-b');
    final clientA = ApiClient(
      client: MockClient(respond),
      tokenProvider: () => holderA.token,
    );
    final clientB = ApiClient(
      client: MockClient(respond),
      tokenProvider: () => holderB.token,
    );

    await clientA.get('/me?user=a');
    await clientB.get('/me?user=b');

    holderA.setToken(null);
    final anonymous = ApiClient(
      client: MockClient((request) async {
        expect(request.headers.containsKey('Authorization'), isFalse);
        return http.Response('{}', 200);
      }),
      tokenProvider: () => holderA.token,
    );
    await anonymous.get('/me');
  });

  test('invokes the unauthorized callback before raising the failure', () async {
    var called = false;
    final client = ApiClient(
      client: MockClient((request) async => http.Response('{"detail":"Expired"}', 401)),
      onUnauthorized: () async => called = true,
    );

    await expectLater(client.get('/me'), throwsA(anything));
    await Future<void>.delayed(Duration.zero);

    expect(called, isTrue);
  });

  test('network failures are friendly and do not leak host lookup details', () async {
    final client = ApiClient(
      client: MockClient((request) async {
        throw http.ClientException(
          "Failed host lookup: 'api.paraphraseme.invalid'",
        );
      }),
    );

    await expectLater(
      client.get('/auth/login'),
      throwsA(
        isA<NetworkFailure>().having(
          (failure) => failure.message,
          'message',
          'Unable to reach the server. Check your connection and try again.',
        ),
      ),
    );
  });

  test('requests time out with a clear message', () async {
    final client = ApiClient(
      client: MockClient((request) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 5),
    );

    await expectLater(
      client.get('/health'),
      throwsA(
        isA<NetworkFailure>().having(
          (failure) => failure.message,
          'message',
          contains('did not respond in time'),
        ),
      ),
    );
  });

  test('server errors are reported without internal details', () async {
    final client = ApiClient(
      client: MockClient(
        (request) async => http.Response(
          '{"error":{"message":"psycopg connection detail"}}',
          500,
        ),
      ),
    );

    await expectLater(
      client.get('/health'),
      throwsA(
        isA<ServerFailure>().having(
          (failure) => failure.message,
          'message',
          'The server had a problem. Please try again.',
        ),
      ),
    );
  });

  test('an unconfigured client fails with a configuration message', () async {
    final client = ApiClient(
      baseUrl: '',
      client: MockClient((request) async => http.Response('{}', 200)),
    );

    await expectLater(
      client.get('/health'),
      throwsA(
        isA<NetworkFailure>().having(
          (failure) => failure.message,
          'message',
          contains('not configured'),
        ),
      ),
    );
  });
}
