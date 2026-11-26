import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:paraphrase_me/core/network/api_client.dart';
import 'package:paraphrase_me/features/history/data/history_repository.dart';

Map<String, dynamic> historyItemPayload() => <String, dynamic>{
  'id': 'entry-1',
  'original_text': 'Students utilize sources.',
  'result_text': 'Students use sources.',
  'mode': 'academic',
  'strength': 'moderate',
  'source': 'paraphrase',
  'is_saved': true,
  'created_at': '2026-02-01T12:00:00Z',
}; // the test verifies that the history repo can load, delete, clear and update the saved state of history items correctly.

http.Response jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: <String, String>{'content-type': 'application/json'},
);

void main() {
  test(
    'loads history with server-side filters and the user token',
    () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/v1/history');
        expect(request.headers['Authorization'], 'Bearer history-token');
        expect(request.url.queryParameters['query'], 'sources');
        expect(request.url.queryParameters['mode'], 'academic');
        expect(request.url.queryParameters['saved'], 'true');
        expect(request.url.queryParameters['limit'], '25');
        expect(request.url.queryParameters['offset'], '10');
        return jsonResponse(<String, dynamic>{
          'items': <dynamic>[historyItemPayload()],
          'total': 1,
          'limit': 25,
          'offset': 10,
        }, 200);
      });
      final repository = HistoryRepository(
        client: ApiClient(client: client, tokenProvider: () => 'history-token'),
      );

      final result = await repository.load(
        query: 'sources',
        mode: 'academic',
        saved: true,
        limit: 25,
        offset: 10,
      );

      expect(result.total, 1);
      expect(result.limit, 25);
      expect(result.offset, 10);
      expect(result.items, hasLength(1));
      expect(result.items.first.id, 'entry-1');
      expect(result.items.first.originalText, 'Students utilize sources.');
      expect(result.items.first.rewrittenText, 'Students use sources.');
      expect(result.items.first.mode, 'academic');
      expect(result.items.first.strength, 'moderate');
      expect(result.items.first.source, 'paraphrase');
      expect(result.items.first.isSaved, isTrue);
      expect(
        result.items.first.createdAt,
        DateTime.parse('2026-02-01T12:00:00Z'),
      );
    },
  ); // test verifies that the history repo can load hisory items with server-side filters and the user token correctly.

  test('deletes one entry, clears all, and toggles saved', () async {
    final calls = <String>[];
    final client = MockClient((request) async {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['Authorization'], 'Bearer history-token');
      if (request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body, <String, dynamic>{'is_saved': false});
        return jsonResponse(
          <String, dynamic>{...historyItemPayload(), 'is_saved': false},
          200,
        ); // test verifies that the history repo can delete a single entry.
      }
      return http.Response('', 204);
    });
    final repository = HistoryRepository(
      client: ApiClient(client: client, tokenProvider: () => 'history-token'),
    );

    await repository.delete('entry 1');
    await repository.clearAll();
    final updated = await repository.setSaved('entry-2', false);

    expect(
      calls,
      <String>[
        'DELETE /api/v1/history/entry%201',
        'DELETE /api/v1/history',
        'PATCH /api/v1/history/entry-2',
      ],
    ); // test verifies that the history repo can delete a single entry and etc.
    expect(updated.isSaved, isFalse);
  });
}
