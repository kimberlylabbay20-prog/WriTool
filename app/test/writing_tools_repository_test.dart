import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:paraphrase_me/core/error/failure.dart';
import 'package:paraphrase_me/core/network/api_client.dart';
import 'package:paraphrase_me/features/writing_tools/data/writing_tools_repository.dart';

http.Response _response(Map<String, dynamic> body) => http.Response(
      jsonEncode(body),
      200,
      headers: <String, String>{'content-type': 'application/json'},
    );

Map<String, dynamic> get _metadata => <String, dynamic>{
      'provider': 'local_transform',
      'model': 'local-rules-v1',
      'usage': <String, dynamic>{
        'prompt_tokens': 3,
        'completion_tokens': 4,
        'total_tokens': 7,
        'requests': 1,
      },
      'warnings': <String>[],
    };

void main() {
  test('grammar request maps text and parses corrections', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/writing-tools/grammar');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['text'], 'The the class agreed.');
      return _response(<String, dynamic>{
        ..._metadata,
        'text': 'The class agreed.',
        'issues': <dynamic>[
          <String, dynamic>{
            'original': 'The the',
            'suggestion': 'The',
            'explanation': 'Removed a repeated word.',
          },
        ],
      });
    });
    final repository = WritingToolsRepository(client: ApiClient(client: client));

    final result = await repository.improveGrammar('The the class agreed.');

    expect(result.text, 'The class agreed.');
    expect(result.issues.single.original, 'The the');
    expect(result.metadata.usage.totalTokens, 7);
  });

  test('summary request maps depth and parses all four sections', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/writing-tools/summarize');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['depth'], 'detailed');
      return _response(<String, dynamic>{
        ..._metadata,
        'short': 'A short summary.',
        'detailed': 'A detailed summary.',
        'main_ideas': <dynamic>['First idea.'],
        'key_points': <dynamic>['First point.', 'Second point.'],
      });
    });
    final repository = WritingToolsRepository(client: ApiClient(client: client));

    final result = await repository.summarize('A long passage.', 'Detailed');

    expect(result.short, 'A short summary.');
    expect(result.detailed, 'A detailed summary.');
    expect(result.mainIdeas, hasLength(1));
    expect(result.keyPoints, hasLength(2));
  });

  test('sentence request includes the selected sentence', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/writing-tools/sentences');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['sentence'], 'He go to school.');
      return _response(<String, dynamic>{
        ..._metadata,
        'sentence': 'He go to school.',
        'passage': 'He go to school. It is nearby.',
        'alternatives': <dynamic>['He goes to school.', 'He attends school.'],
      });
    });
    final repository = WritingToolsRepository(client: ApiClient(client: client));

    final result = await repository.rewriteSentences(
      'He go to school. It is nearby.',
      'He go to school.',
    );

    expect(result.sentence, 'He go to school.');
    expect(result.alternatives, hasLength(2));
  });

  test('vocabulary and tone requests map tone labels to wire values', () async {
    final tones = <String>[];
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      tones.add(body['tone'] as String);
      return _response(<String, dynamic>{
        ..._metadata,
        'text': 'Students use clear sources.',
        'tone': body['tone'],
        'suggestions': <dynamic>[
          <String, dynamic>{
            'original': 'utilize',
            'suggestion': 'use',
            'reason': 'Plainer wording.',
          },
        ],
      });
    });
    final repository = WritingToolsRepository(client: ApiClient(client: client));

    await repository.enhanceVocabulary('Students utilize sources.', 'Simple');
    await repository.adjustTone('Students utilize sources.', 'Conversational');

    expect(tones, <String>['simple', 'conversational']);
  });

  test('compare request sends both versions and parses highlights', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/writing-tools/compare');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['original'], '20 sources');
      expect(body['revised'], '30 sources');
      return _response(<String, dynamic>{
        'original': '20 sources',
        'revised': '30 sources',
        'segments': <dynamic>[
          <String, dynamic>{'type': 'removed', 'text': '20', 'meaningful': true},
          <String, dynamic>{'type': 'added', 'text': '30', 'meaningful': true},
        ],
        'added': 1,
        'removed': 1,
        'has_changes': true,
      });
    });
    final repository = WritingToolsRepository(client: ApiClient(client: client));

    final result = await repository.compare('20 sources', '30 sources');

    expect(result.hasChanges, isTrue);
    expect(result.segments.where((segment) => segment.meaningful), hasLength(2));
  });

  test('repository surfaces backend errors safely', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'error': <String, dynamic>{
            'code': 'INVALID_TOOL_INPUT',
            'message': 'Enter some text before using a writing tool.',
          },
        }),
        422,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final repository = WritingToolsRepository(client: ApiClient(client: client));

    await expectLater(
      repository.improveGrammar('Some text'),
      throwsA(
        isA<ServerFailure>()
            .having((failure) => failure.message, 'message', 'Enter some text before using a writing tool.')
            .having((failure) => failure.statusCode, 'statusCode', 422),
      ),
    );
  });
}
