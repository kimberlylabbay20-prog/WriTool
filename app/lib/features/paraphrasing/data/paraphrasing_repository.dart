import 'dart:async';
import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/network/api_client.dart';
import '../domain/rewrite_result.dart';

class ParaphrasingRepository {
  ParaphrasingRepository({ApiClient? client}) : _client = client ?? ApiClient();

  static const Map<String, String> _modeValues = <String, String>{
    'Standard': 'standard',
    'Academic': 'academic',
    'Simple': 'simple',
    'Formal': 'formal',
    'Fluent': 'fluent',
    'Shorter': 'shorter',
    'Expanded': 'expanded',
    'Creative': 'creative',
  };

  static const Map<String, String> _strengthValues = <String, String>{
    'Light': 'light',
    'Moderate': 'moderate',
    'Extensive': 'extensive',
  };

  final ApiClient _client;

  Future<RewriteResult> rewrite({
    required String text,
    required String mode,
    required String strength,
  }) async {
    try {
      final response = await _client
          .postJson(
            '/paraphrase',
            body: jsonEncode(<String, String>{
              'text': text.trim(),
              'mode': _modeValues[mode] ?? 'standard',
              'strength': _strengthValues[strength] ?? 'moderate',
            }),
          )
          .timeout(const Duration(seconds: 35));

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ServerFailure('The writing service returned an unexpected response.');
      }
      final result = RewriteResult.fromJson(decoded);
      if (result.text.isEmpty) {
        throw const ServerFailure('The writing service returned no rewritten text.');
      }
      return result;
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
