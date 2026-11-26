import 'document_block.dart';
import 'document_format.dart';
import 'document_source.dart';

export 'document_format.dart';
export 'document_source.dart';

class DocumentItem {
  const DocumentItem({
    required this.id,
    required this.name,
    required this.path,
    required this.format,
    required this.sizeBytes,
    required this.importedAt,
    this.updatedAt,
    this.blocks = const <DocumentBlock>[],
    this.warnings = const <String>[],
    this.failedChunks = const <int>[],
    this.isProcessed = false,
    this.source = DocumentSource.imported,
    this.sourceId,
  });

  final String id;
  final String name;
  final String path;
  final DocumentFormat format;
  final int sizeBytes;
  final DateTime importedAt;
  final DateTime? updatedAt;
  final List<DocumentBlock> blocks;
  final List<String> warnings;
  final List<int> failedChunks;
  final bool isProcessed;
  final DocumentSource source;
  final String? sourceId;

  DateTime get modifiedAt => updatedAt ?? importedAt;

  String get previewText => blocks
      .map((block) => block.isHeading ? '# ${block.text}' : block.text)
      .join('\n\n');

  bool get hasPreview => blocks.isNotEmpty;

  factory DocumentItem.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(String key, DateTime fallback) {
      final value = json[key] as String?;
      if (value == null) return fallback;
      return DateTime.tryParse(value) ?? fallback;
    }

    final importedAt = parseDate('importedAt', DateTime.now());
    final formatName = json['format'] as String?;
    final sourceName = json['source'] as String?;
    return DocumentItem(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Untitled document',
      path: (json['path'] as String?) ?? '',
      format: DocumentFormat.values.firstWhere(
        (value) => value.name == formatName,
        orElse: () => DocumentFormat.txt,
      ),
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      importedAt: importedAt,
      updatedAt: json['updatedAt'] == null ? null : parseDate('updatedAt', importedAt),
      blocks: ((json['blocks'] as List<dynamic>?) ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(DocumentBlock.fromJson)
          .toList(growable: false),
      warnings: ((json['warnings'] as List<dynamic>?) ?? const <dynamic>[])
          .map((value) => value.toString())
          .toList(growable: false),
      failedChunks: ((json['failedChunks'] as List<dynamic>?) ?? const <dynamic>[])
          .map((value) => value is int ? value : int.tryParse(value.toString()) ?? 0)
          .toList(growable: false),
      isProcessed: json['isProcessed'] as bool? ?? false,
      source: DocumentSource.values.firstWhere(
        (value) => value.name == sourceName,
        orElse: () => DocumentSource.imported,
      ),
      sourceId: json['sourceId'] as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'path': path,
        'format': format.name,
        'sizeBytes': sizeBytes,
        'importedAt': importedAt.toIso8601String(),
        'updatedAt': modifiedAt.toIso8601String(),
        'blocks': blocks.map((block) => block.toJson()).toList(),
        'warnings': warnings,
        'failedChunks': failedChunks,
        'isProcessed': isProcessed,
        'source': source.name,
        'sourceId': sourceId,
      };

  DocumentItem copyWith({
    String? name,
    List<DocumentBlock>? blocks,
    List<String>? warnings,
    List<int>? failedChunks,
    bool? isProcessed,
    DateTime? updatedAt,
  }) {
    return DocumentItem(
      id: id,
      name: name ?? this.name,
      path: path,
      format: format,
      sizeBytes: sizeBytes,
      importedAt: importedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      blocks: blocks ?? this.blocks,
      warnings: warnings ?? this.warnings,
      failedChunks: failedChunks ?? this.failedChunks,
      isProcessed: isProcessed ?? this.isProcessed,
      source: source,
      sourceId: sourceId,
    );
  }
}
