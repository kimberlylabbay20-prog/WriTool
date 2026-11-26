import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:paraphrase_me/core/error/failure.dart';
import 'package:paraphrase_me/core/network/api_client.dart';
import 'package:paraphrase_me/features/paraphrasing/data/paraphrasing_repository.dart';

void main() {
  test('repository sends mapped values and decodes the service result', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/paraphrase');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['mode'], 'academic');
      expect(body['strength'], 'extensive');
      expect(body['text'], 'Students utilize 20 sources in 2024.');

      return http.Response(
        jsonEncode(<String, dynamic>{
          'text': 'Students use 20 sources in 2024.',
          'mode': 'academic',
          'strength': 'extensive',
          'provider': 'local_transform',
          'model': 'local-rules-v1',
          'usage': <String, dynamic>{
            'prompt_tokens': 3,
            'completion_tokens': 4,
            'total_tokens': 7,
            'requests': 1,
          },
          'warnings': <String>[],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final repository = ParaphrasingRepository(
      client: ApiClient(client: client),
    );

    final result = await repository.rewrite(
      text: 'Students utilize 20 sources in 2024.',
      mode: 'Academic',
      strength: 'Extensive',
    ); // The test verifies that the repo sends the correct request and decodes the response into a rewriteresult.

    expect(result.text, 'Students use 20 sources in 2024.');
    expect(result.mode, 'academic');
    expect(result.strength, 'extensive');
    expect(result.usage.totalTokens, 7);
    expect(result.warnings, isEmpty);
  }); //test

  test('repository surfaces safe backend error messages', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'error': <String, dynamic>{
            'code': 'PROVIDER_UNAVAILABLE',
            'message': 'The writing service is unavailable.',
          },
        }),
        503,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final repository = ParaphrasingRepository(
      client: ApiClient(client: client),
    );

    expect(
      () => repository.rewrite(
        text: 'Rewrite this passage.',
        mode: 'Standard',
        strength: 'Light',
      ),
      throwsA(
        isA<ServerFailure>()
            .having(
              (failure) => failure.message,
              'message',
              'The writing service is unavailable.',
            )
            .having((failure) => failure.statusCode, 'statusCode', 503),
      ), // the test verifies that the repo surfaces safe backend error messages correctly.
    );
  });
}
