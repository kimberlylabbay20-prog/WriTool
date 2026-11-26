class RewriteUsage {
  const RewriteUsage({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    required this.requests,
  });

  factory RewriteUsage.fromJson(Map<String, dynamic> json) {
    return RewriteUsage(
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

class RewriteResult {
  const RewriteResult({
    required this.text,
    required this.mode,
    required this.strength,
    required this.usage,
    this.model,
    this.warnings = const <String>[],
  });

  factory RewriteResult.fromJson(Map<String, dynamic> json) {
    final warnings = json['warnings'];
    return RewriteResult(
      text: (json['text'] as String?)?.trim() ?? '',
      mode: (json['mode'] as String?) ?? '',
      strength: (json['strength'] as String?) ?? '',
      model: json['model'] as String?,
      usage: RewriteUsage.fromJson((json['usage'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{}),
      warnings: warnings is List
          ? warnings.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }

  final String text;
  final String mode;
  final String strength;
  final RewriteUsage usage;
  final String? model;
  final List<String> warnings;
}
