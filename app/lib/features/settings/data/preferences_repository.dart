import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/network/api_client.dart';
import '../domain/account_preferences.dart';

class PreferencesRepository {
  PreferencesRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<AccountPreferences> load() async {
    final response = await _client.get('/me/preferences');
    return _decode(response.body);
  }

  Future<AccountPreferences> save({
    bool? saveHistory,
    bool? keepDocuments,
  }) async {
    final body = <String, bool>{
      'save_history': ?saveHistory,
      'keep_documents': ?keepDocuments,
    };
    final response = await _client.putJson(
      '/me/preferences',
      body: jsonEncode(body),
    );
    return _decode(response.body);
  }

  AccountPreferences _decode(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const ServerFailure('The server returned an unexpected response.');
      }
      return AccountPreferences.fromJson(decoded);
    } on FormatException {
      throw const ServerFailure('The server returned an unreadable response.');
    }
  }
}
