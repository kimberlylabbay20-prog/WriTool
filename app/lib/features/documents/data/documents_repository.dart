import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core/error/failure.dart';
import '../../../core/network/api_client.dart';
import '../domain/document_block.dart';
import '../domain/document_format.dart';
import '../domain/document_payload.dart';

class DocumentsRepository {
  DocumentsRepository({ApiClient? client}) : _client = client ?? ApiClient();

  static const int maxBytes = 10 * 1024 * 1024;
  static const Duration requestTimeout = Duration(seconds: 60);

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

  Future<DocumentPayload> importFile({
    required String path,
    required String filename,
  }) async {
    final bytes = await _readChecked(path);
    return _parsePayload(
      await _timed(
        _client.postMultipart(
          '/documents/import',
          field: 'file',
          filename: filename,
          bytes: bytes,
        ),
      ),
    );
  }

  Future<DocumentPayload> processFile({
    required String path,
    required String filename,
    required String mode,
    required String strength,
  }) async {
    final bytes = await _readChecked(path);
    return _parsePayload(
      await _timed(
        _client.postMultipart(
          '/documents/process',
          field: 'file',
          filename: filename,
          bytes: bytes,
          fields: <String, String>{
            'mode': _modeValues[mode] ?? 'standard',
            'strength': _strengthValues[strength] ?? 'moderate',
          },
        ),
      ),
    );
  }

  Future<Uint8List> exportFile({
    required String filename,
    required DocumentFormat format,
    required List<DocumentBlock> blocks,
  }) async {
    final response = await _timed(
      _client.postJson(
        '/documents/export',
        body: jsonEncode(<String, dynamic>{
          'filename': filename,
          'format': format.name,
          'blocks': blocks.map((block) => block.toJson()).toList(),
        }),
      ),
    );
    return response.bodyBytes;
  }

  Future<List<int>> _readChecked(String path) async {
    final file = File(path);
    final length = await file.length();
    if (length == 0) {
      throw const UnexpectedFailure('The selected file is empty.');
    }
    if (length > maxBytes) {
      throw const UnexpectedFailure('Files must be 10 MB or smaller.');
    }
    return file.readAsBytes();
  }

  Future<http.Response> _timed(Future<http.Response> operation) async {
    try {
      return await operation.timeout(requestTimeout);
    } on TimeoutException {
      throw const NetworkFailure(
        'The document service took too long to respond. Try again.',
      );
    }
  }

  DocumentPayload _parsePayload(http.Response response) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const ServerFailure('The document service returned an unreadable response.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ServerFailure('The document service returned an unexpected response.');
    }
    return DocumentPayload.fromJson(decoded);
  }
}
