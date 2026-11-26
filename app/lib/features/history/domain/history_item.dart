class HistoryItem {
  const HistoryItem({
    required this.id,
    required this.originalText,
    required this.rewrittenText,
    required this.mode,
    required this.createdAt,
    this.strength = 'moderate',
    this.source = '',
    this.isSaved = false,
  });

  final String id;
  final String originalText;
  final String rewrittenText;
  final String mode;
  final DateTime createdAt;
  final String strength;
  final String source;
  final bool isSaved;

  factory HistoryItem.fromJson(Map<String, dynamic> json) => HistoryItem(
        id: json['id'] as String? ?? '',
        originalText: json['original_text'] as String? ?? '',
        rewrittenText: json['result_text'] as String? ?? '',
        mode: json['mode'] as String? ?? 'standard',
        strength: json['strength'] as String? ?? 'moderate',
        source: json['source'] as String? ?? '',
        isSaved: json['is_saved'] as bool? ?? false,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'original_text': originalText,
        'result_text': rewrittenText,
        'mode': mode,
        'strength': strength,
        'source': source,
        'is_saved': isSaved,
        'created_at': createdAt.toIso8601String(),
      };

  HistoryItem copyWith({bool? isSaved}) => HistoryItem(
        id: id,
        originalText: originalText,
        rewrittenText: rewrittenText,
        mode: mode,
        createdAt: createdAt,
        strength: strength,
        source: source,
        isSaved: isSaved ?? this.isSaved,
      );
}
