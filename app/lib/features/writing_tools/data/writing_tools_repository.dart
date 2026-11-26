import 'dart:async';
import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/network/api_client.dart';
import '../domain/tool_result.dart';

class WritingToolsRepository {
  WritingToolsRepository({ApiClient? client}) : _client = client ?? ApiClient();

  static const Map<String, String> toneValues = <String, String>{
    'Formal': 'formal',
    'Academic': 'academic',
    'Professional': 'professional',
    'Simple': 'simple',
    'Conversational': 'conversational',
  };

  static const Map<String, String> depthValues = <String, String>{
    'Short': 'short',
    'Detailed': 'detailed',
  };

  final ApiClient _client;

  Future<GrammarResult> improveGrammar(String text) async {
    final json = await _post('/writing-tools/grammar', <String, Object>{
      'text': text.trim(),
    });
    return GrammarResult.fromJson(json);
  }

  Future<SummaryResult> summarize(String text, String depth) async {
    final json = await _post('/writing-tools/summarize', <String, Object>{
      'text': text.trim(),
      'depth': depthValues[depth] ?? 'short',
    });
    return SummaryResult.fromJson(json);
  }

  Future<SentenceRewriteResult> rewriteSentences(
    String text,
    String? sentence,
  ) async {
    final body = <String, Object>{'text': text.trim()};
    if (sentence != null && sentence.trim().isNotEmpty) {
      body['sentence'] = sentence.trim();
    }
    return SentenceRewriteResult.fromJson(
      await _post('/writing-tools/sentences', body),
    );
  }

  Future<VocabularyResult> enhanceVocabulary(
    String text,
    String tone,
  ) async {
    final json = await _post('/writing-tools/vocabulary', <String, Object>{
      'text': text.trim(),
      'tone': toneValues[tone] ?? 'professional',
    });
    return VocabularyResult.fromJson(json);
  }

  Future<ToneResult> adjustTone(String text, String tone) async {
    final json = await _post('/writing-tools/tone', <String, Object>{
      'text': text.trim(),
      'tone': toneValues[tone] ?? 'professional',
    });
    return ToneResult.fromJson(json);
  }

  Future<ComparisonResult> compare(
    String original,
    String revised,
  ) async {
    final json = await _post('/writing-tools/compare', <String, Object>{
      'original': original.trim(),
      'revised': revised.trim(),
    });
    return ComparisonResult.fromJson(json);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, Object> body,
  ) async {
    try {
      final response = await _client
          .postJson(path, body: jsonEncode(body))
          .timeout(const Duration(seconds: 35));
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ServerFailure(
          'The writing service returned an unexpected response.',
        );
      }
      return decoded;
    } on TimeoutException {
      throw const NetworkFailure(
        'The writing service took too long to respond. Try again.',
      );
    } on FormatException {
      throw const ServerFailure('The writing service returned an unreadable response.');
    } on Failure {
      rethrow;
    }
  }
}
