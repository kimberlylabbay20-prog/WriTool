class ToolUsage {
  const ToolUsage({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    required this.requests,
  });

  factory ToolUsage.fromJson(Map<String, dynamic> json) {
    return ToolUsage(
      promptTokens: (json['prompt_tokens'] as num?)?.toInt() ?? 0,
      completionTokens: (json['completion_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      requests: (json['requests'] as num?)?.toInt() ?? 1,
    );
  }

  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int requests;
}

class ToolMetadata {
  const ToolMetadata({
    required this.provider,
    required this.usage,
    this.model,
    this.warnings = const <String>[],
  });

  factory ToolMetadata.fromJson(Map<String, dynamic> json) {
    final warnings = json['warnings'];
    return ToolMetadata(
      provider: _readString(json['provider'], 'provider'),
      usage: ToolUsage.fromJson(_readMap(json['usage'])),
      model: json['model'] as String?,
      warnings: warnings is List
          ? warnings.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }

  final String provider;
  final String? model;
  final ToolUsage usage;
  final List<String> warnings;
}

String _readString(Object? value, String field) {
  if (value is String && value.isNotEmpty) return value;
  throw FormatException('Missing $field in tool response.');
}

Map<String, dynamic> _readMap(Object? value) {
  if (value is Map) return value.cast<String, dynamic>();
  return const <String, dynamic>{};
}

List<String> _readList(Object? value, String field) {
  if (value is! List) throw FormatException('Missing $field in tool response.');
  return value.whereType<String>().toList(growable: false);
}

class GrammarIssue {
  const GrammarIssue({
    required this.original,
    required this.suggestion,
    required this.explanation,
  });

  factory GrammarIssue.fromJson(Map<String, dynamic> json) => GrammarIssue(
        original: _readString(json['original'], 'original'),
        suggestion: _readString(json['suggestion'], 'suggestion'),
        explanation: json['explanation'] as String? ?? '',
      );

  final String original;
  final String suggestion;
  final String explanation;
}

class GrammarResult {
  const GrammarResult({
    required this.text,
    required this.issues,
    required this.metadata,
  });

  factory GrammarResult.fromJson(Map<String, dynamic> json) {
    final issues = json['issues'];
    return GrammarResult(
      text: _readString(json['text'], 'corrected text'),
      issues: issues is List
          ? issues
              .whereType<Map>()
              .map((item) => GrammarIssue.fromJson(item.cast<String, dynamic>()))
              .toList(growable: false)
          : const <GrammarIssue>[],
      metadata: ToolMetadata.fromJson(json),
    );
  }

  final String text;
  final List<GrammarIssue> issues;
  final ToolMetadata metadata;
}

class SummaryResult {
  const SummaryResult({
    required this.short,
    required this.detailed,
    required this.mainIdeas,
    required this.keyPoints,
    required this.metadata,
  });

  factory SummaryResult.fromJson(Map<String, dynamic> json) => SummaryResult(
        short: _readString(json['short'], 'short summary'),
        detailed: _readString(json['detailed'], 'detailed summary'),
        mainIdeas: _readList(json['main_ideas'], 'main ideas'),
        keyPoints: _readList(json['key_points'], 'key points'),
        metadata: ToolMetadata.fromJson(json),
      );

  final String short;
  final String detailed;
  final List<String> mainIdeas;
  final List<String> keyPoints;
  final ToolMetadata metadata;
}

class SentenceRewriteResult {
  const SentenceRewriteResult({
    required this.sentence,
    required this.passage,
    required this.alternatives,
    required this.metadata,
  });

  factory SentenceRewriteResult.fromJson(Map<String, dynamic> json) =>
      SentenceRewriteResult(
        sentence: _readString(json['sentence'], 'sentence'),
        passage: _readString(json['passage'], 'passage'),
        alternatives: _readList(json['alternatives'], 'alternatives'),
        metadata: ToolMetadata.fromJson(json),
      );

  final String sentence;
  final String passage;
  final List<String> alternatives;
  final ToolMetadata metadata;
}

class VocabularySuggestion {
  const VocabularySuggestion({
    required this.original,
    required this.suggestion,
    required this.reason,
  });

  factory VocabularySuggestion.fromJson(Map<String, dynamic> json) =>
      VocabularySuggestion(
        original: _readString(json['original'], 'original'),
        suggestion: _readString(json['suggestion'], 'suggestion'),
        reason: json['reason'] as String? ?? '',
      );

  final String original;
  final String suggestion;
  final String reason;
}

class VocabularyResult {
  const VocabularyResult({
    required this.text,
    required this.suggestions,
    required this.metadata,
  });

  factory VocabularyResult.fromJson(Map<String, dynamic> json) {
    final suggestions = json['suggestions'];
    return VocabularyResult(
      text: _readString(json['text'], 'revised text'),
      suggestions: suggestions is List
          ? suggestions
              .whereType<Map>()
              .map(
                (item) => VocabularySuggestion.fromJson(item.cast<String, dynamic>()),
              )
              .toList(growable: false)
          : const <VocabularySuggestion>[],
      metadata: ToolMetadata.fromJson(json),
    );
  }

  final String text;
  final List<VocabularySuggestion> suggestions;
  final ToolMetadata metadata;
}

class ToneResult {
  const ToneResult({
    required this.text,
    required this.tone,
    required this.metadata,
  });

  factory ToneResult.fromJson(Map<String, dynamic> json) => ToneResult(
        text: _readString(json['text'], 'revised text'),
        tone: _readString(json['tone'], 'tone'),
        metadata: ToolMetadata.fromJson(json),
      );

  final String text;
  final String tone;
  final ToolMetadata metadata;
}

class ComparisonSegment {
  const ComparisonSegment({
    required this.type,
    required this.text,
    required this.meaningful,
  });

  factory ComparisonSegment.fromJson(Map<String, dynamic> json) =>
      ComparisonSegment(
        type: _readString(json['type'], 'segment type'),
        text: (json['text'] as String?) ?? '',
        meaningful: json['meaningful'] as bool? ?? false,
      );

  final String type;
  final String text;
  final bool meaningful;
}

class ComparisonResult {
  const ComparisonResult({
    required this.original,
    required this.revised,
    required this.segments,
    required this.added,
    required this.removed,
    required this.hasChanges,
  });

  factory ComparisonResult.fromJson(Map<String, dynamic> json) {
    final segments = json['segments'];
    return ComparisonResult(
      original: _readString(json['original'], 'original'),
      revised: _readString(json['revised'], 'revised'),
      segments: segments is List
          ? segments
              .whereType<Map>()
              .map((item) => ComparisonSegment.fromJson(item.cast<String, dynamic>()))
              .toList(growable: false)
          : const <ComparisonSegment>[],
      added: (json['added'] as num?)?.toInt() ?? 0,
      removed: (json['removed'] as num?)?.toInt() ?? 0,
      hasChanges: json['has_changes'] as bool? ?? false,
    );
  }

  final String original;
  final String revised;
  final List<ComparisonSegment> segments;
  final int added;
  final int removed;
  final bool hasChanges;
}
