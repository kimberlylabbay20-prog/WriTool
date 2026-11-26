import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/network/api_client.dart';
import '../domain/history_item.dart';

class HistoryResult {
  const HistoryResult({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<HistoryItem> items;
  final int total;
  final int limit;
  final int offset;

  factory HistoryResult.fromJson(Map<String, dynamic> json) => HistoryResult(
        items: (json['items'] as List<dynamic>? ?? <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(HistoryItem.fromJson)
            .toList(),
        total: json['total'] as int? ?? 0,
        limit: json['limit'] as int? ?? 100,
        offset: json['offset'] as int? ?? 0,
      );
}

class HistoryRepository {
  HistoryRepository({ApiClient? client}) : _client = client ?? ApiClient();

  static const int defaultLimit = 100;

  final ApiClient _client;

  Future<HistoryResult> load({
    String query = '',
    String? mode,
    bool? saved,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final parameters = <String, String>{
      if (query.trim().isNotEmpty) 'query': query.trim(),
      if (mode != null && mode.isNotEmpty) 'mode': mode,
      if (saved != null) 'saved': saved.toString(),
      'limit': '${limit.clamp(1, defaultLimit)}',
      'offset': '${offset < 0 ? 0 : offset}',
    };
    final response = await _client.get(
      '/history?${Uri(queryParameters: parameters).query}',
    );
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ServerFailure('The server returned an unexpected response.');
      }
      return HistoryResult.fromJson(decoded);
    } on FormatException {
      throw const ServerFailure('The server returned an unreadable response.');
    }
  }

  Future<void> delete(String id) async {
    await _client.delete('/history/${Uri.encodeComponent(id)}');
  }

  Future<void> clearAll() async {
    await _client.delete('/history');
  }

  Future<HistoryItem> setSaved(String id, bool isSaved) async {
    final response = await _client.patchJson(
      '/history/${Uri.encodeComponent(id)}',
      body: jsonEncode(<String, bool>{'is_saved': isSaved}),
    );
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ServerFailure('The server returned an unexpected response.');
      }
      return HistoryItem.fromJson(decoded);
    } on FormatException {
      throw const ServerFailure('The server returned an unreadable response.');
    }
  }
}
