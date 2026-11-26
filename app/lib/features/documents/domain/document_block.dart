enum DocumentBlockKind { paragraph, heading }

class DocumentBlock {
  const DocumentBlock({
    required this.text,
    this.kind = DocumentBlockKind.paragraph,
    this.style = 'Normal',
    this.bold = false,
    this.italic = false,
    this.underline = false,
  });

  factory DocumentBlock.fromJson(Map<String, dynamic> json) {
    return DocumentBlock(
      text: (json['text'] as String?) ?? '',
      kind: json['kind'] == 'heading'
          ? DocumentBlockKind.heading
          : DocumentBlockKind.paragraph,
      style: (json['style'] as String?) ?? 'Normal',
      bold: json['bold'] as bool? ?? false,
      italic: json['italic'] as bool? ?? false,
      underline: json['underline'] as bool? ?? false,
    );
  }

  final String text;
  final DocumentBlockKind kind;
  final String style;
  final bool bold;
  final bool italic;
  final bool underline;

  bool get isHeading => kind == DocumentBlockKind.heading;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'text': text,
        'kind': isHeading ? 'heading' : 'paragraph',
        'style': style,
        'bold': bold,
        'italic': italic,
        'underline': underline,
      };
}
