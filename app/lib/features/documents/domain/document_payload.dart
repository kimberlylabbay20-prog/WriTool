import 'document_block.dart';

class DocumentPayload {
  const DocumentPayload({
    required this.filename,
    required this.format,
    required this.blocks,
    this.warnings = const <String>[],
    this.failedChunks = const <int>[],
  });

  factory DocumentPayload.fromJson(Map<String, dynamic> json) {
    final rawBlocks = json['blocks'];
    final rawWarnings = json['warnings'];
    final rawFailures = json['failed_chunks'];
    return DocumentPayload(
      filename: (json['filename'] as String?) ?? '',
      format: (json['format'] as String?) ?? '',
      blocks: rawBlocks is List
          ? rawBlocks
              .whereType<Map>()
              .map((block) => DocumentBlock.fromJson(block.cast<String, dynamic>()))
              .toList(growable: false)
          : const <DocumentBlock>[],
      warnings: rawWarnings is List
          ? rawWarnings.whereType<String>().toList(growable: false)
          : const <String>[],
      failedChunks: rawFailures is List
          ? rawFailures.whereType<int>().toList(growable: false)
          : const <int>[],
    );
  }

  final String filename;
  final String format;
  final List<DocumentBlock> blocks;
  final List<String> warnings;
  final List<int> failedChunks;

  String get previewText => blocks
      .map((block) => block.isHeading ? '# ${block.text}' : block.text)
      .join('\n\n');
}
