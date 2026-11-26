import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:paraphrase_me/core/network/api_client.dart';
import 'package:paraphrase_me/features/documents/data/documents_repository.dart';
import 'package:paraphrase_me/features/documents/domain/document_block.dart';
import 'package:paraphrase_me/features/documents/domain/document_format.dart';

void main() {
  test('documents repository decodes imported blocks', () async {
    final file = File(
      '${Directory.systemTemp.path}/pm_import_${DateTime.now().microsecondsSinceEpoch}.txt',
    );
    await file.writeAsString('# Heading\n\nBody ✓');
    addTearDown(() async {
      if (await file.exists()) await file.delete();
    });

    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/documents/import');
      expect(
        request.headers['content-type'],
        startsWith('multipart/form-data'),
      );
      return http.Response(
        jsonEncode(<String, dynamic>{
          'filename': 'notes.txt',
          'format': 'txt',
          'blocks': <dynamic>[
            <String, dynamic>{
              'text': 'Heading',
              'kind': 'heading',
              'style': 'Heading 1',
            },
            <String, dynamic>{'text': 'Body ✓', 'kind': 'paragraph'},
          ],
          'warnings': <String>[],
          'failed_chunks': <int>[],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final repository = DocumentsRepository(client: ApiClient(client: client));

    final payload = await repository.importFile(
      path: file.path,
      filename: 'notes.txt',
    );

    expect(payload.blocks, hasLength(2));
    expect(payload.blocks.first.isHeading, isTrue);
    expect(payload.previewText, contains('Body ✓'));
  }); //test

  test('documents repository sends blocks for export', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/documents/export');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['format'], 'docx');
      expect((body['blocks'] as List).first['text'], 'Heading');
      return http.Response.bytes(
        utf8.encode('exported-document'),
        200,
        headers: <String, String>{
          'content-type':
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        }, //document/vnd.
      );
    });
    final repository = DocumentsRepository(client: ApiClient(client: client));

    final bytes = await repository.exportFile(
      filename: 'notes.docx',
      format: DocumentFormat.docx,
      blocks: const <DocumentBlock>[
        DocumentBlock(text: 'Heading', kind: DocumentBlockKind.heading),
      ],
    );

    expect(utf8.decode(bytes), 'exported-document');
  });
}
