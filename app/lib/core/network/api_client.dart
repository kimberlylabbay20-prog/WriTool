import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../error/failure.dart';

class ApiClient {
  static const Duration defaultTimeout =
      Duration(seconds: AppConfig.requestTimeoutSeconds);

  ApiClient({
    http.Client? client,
    String? baseUrl,
    this.tokenProvider,
    this.onUnauthorized,
    this.timeout = defaultTimeout,
  })  : _client = client ?? http.Client(),
        baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  final http.Client _client;
  final String baseUrl;
  final String? Function()? tokenProvider;
  final Future<void> Function()? onUnauthorized;
  final Duration timeout;

  Uri _uri(String path) {
    if (baseUrl.isEmpty) {
      throw NetworkFailure(
        AppConfig.configurationError ?? 'The app is not configured to reach the server.',
      );
    }
    final suffix = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl${AppConfig.apiPrefix}$suffix');
  }

  Map<String, String> _headers(Map<String, String> headers) {
    final token = tokenProvider?.call();
    if (token == null || token.isEmpty) return headers;
    return <String, String>{
      'Authorization': 'Bearer $token',
      ...headers,
    };
  }

  Future<http.Response> get(
    String path, {
    Map<String, String> headers = const <String, String>{},
  }) {
    return _run(
      () => _client.get(_uri(path), headers: _headers(headers)),
    );
  }

  Future<http.Response> postJson(
    String path, {
    required Object body,
    Map<String, String> headers = const <String, String>{},
  }) {
    return _run(
      () => _client.post(
        _uri(path),
        headers: _headers(<String, String>{
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...headers,
        }),
        body: body,
      ),
    );
  }

  Future<http.Response> putJson(
    String path, {
    required Object body,
    Map<String, String> headers = const <String, String>{},
  }) {
    return _run(
      () => _client.put(
        _uri(path),
        headers: _headers(<String, String>{
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...headers,
        }),
        body: body,
      ),
    );
  }

  Future<http.Response> patchJson(
    String path, {
    required Object body,
    Map<String, String> headers = const <String, String>{},
  }) {
    return _run(
      () => _client.patch(
        _uri(path),
        headers: _headers(<String, String>{
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...headers,
        }),
        body: body,
      ),
    );
  }

  Future<http.Response> delete(
    String path, {
    Map<String, String> headers = const <String, String>{},
  }) {
    return _run(
      () => _client.delete(_uri(path), headers: _headers(headers)),
    );
  }

  Future<http.Response> postMultipart(
    String path, {
    required String field,
    required String filename,
    required List<int> bytes,
    Map<String, String> fields = const <String, String>{},
  }) {
    return _run(() async {
      final request = http.MultipartRequest('POST', _uri(path))
        ..headers.addAll(_headers(<String, String>{'Accept': 'application/json'}))
        ..fields.addAll(fields)
        ..files.add(
          http.MultipartFile.fromBytes(field, bytes, filename: filename),
        );
      final streamed = await _client.send(request);
      return http.Response.fromStream(streamed);
    });
  }

  void close() => _client.close();

  Future<http.Response> _run(Future<http.Response> Function() send) async {
    try {
      final response = await send().timeout(timeout);
      return await _ensureSuccess(response);
    } on TimeoutException {
      throw const NetworkFailure(
        'The server did not respond in time. Check your connection and try again.',
      );
    } on SocketException {
      throw const NetworkFailure(_networkMessage);
    } on http.ClientException {
      throw const NetworkFailure(_networkMessage);
    }
  }

  static const String _networkMessage =
      'Unable to reach the server. Check your connection and try again.';

  Future<http.Response> _ensureSuccess(http.Response response) async {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    if (response.statusCode == 401) {
      await onUnauthorized?.call();
    }
    throw ServerFailure(
      _errorMessage(response) ?? 'Request failed with status ${response.statusCode}',
      statusCode: response.statusCode,
    );
  }

  String? _errorMessage(http.Response response) {
    const serverProblem = 'The server had a problem. Please try again.';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final code = error['code'] as String?;
          if (response.statusCode >= 500 &&
              (code == null || code == 'InternalServerError')) {
            return serverProblem;
          }
          final message = error['message'] as String?;
          if (message != null && message.length <= 200) return message;
        }
        if (error is String && error.length <= 200) return error;
        final message = decoded['message'] as String?;
        if (message != null && message.length <= 200) return message;
      }
    } on FormatException {
      return null;
    }
    return response.statusCode >= 500 ? serverProblem : null;
  }
}
