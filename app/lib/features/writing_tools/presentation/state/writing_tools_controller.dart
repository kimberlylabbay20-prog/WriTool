import 'package:flutter/material.dart';

import '../../../../core/error/failure.dart';
import '../../data/writing_tools_repository.dart';
import '../../domain/tool_result.dart';
import '../../domain/writing_tool_info.dart';

class WritingToolsController extends ChangeNotifier {
  WritingToolsController({WritingToolsRepository? repository})
      : _repository = repository ?? WritingToolsRepository();

  static const List<String> tools = WritingToolsCatalog.toolKeys;
  static const List<String> tones = <String>[
    'Formal',
    'Academic',
    'Professional',
    'Simple',
    'Conversational',
  ];
  static const List<String> depths = <String>['Short', 'Detailed'];
  static const int maxCharacters = 8000;

  final WritingToolsRepository _repository;
  final TextEditingController originalController = TextEditingController();
  final TextEditingController revisedController = TextEditingController();

  String _tool = tools.first;
  String _tone = 'Professional';
  String _depth = depths.first;
  String? _selectedSentence;
  Object? _result;
  String? _notice;
  String? _error;
  bool _isLoading = false;
  ComparisonResult? _comparison;
  String? _comparisonError;
  bool _isComparing = false;
  bool _disposed = false;

  String get tool => _tool;
  String get tone => _tone;
  String get depth => _depth;
  String? get selectedSentence => _selectedSentence;
  Object? get result => _result;
  String? get notice => _notice;
  String? get error => _error;
  bool get isLoading => _isLoading;
  ComparisonResult? get comparison => _comparison;
  String? get comparisonError => _comparisonError;
  bool get isComparing => _isComparing;

  GrammarResult? get grammarResult =>
      _result is GrammarResult ? _result as GrammarResult : null;
  SummaryResult? get summaryResult =>
      _result is SummaryResult ? _result as SummaryResult : null;
  SentenceRewriteResult? get sentenceResult =>
      _result is SentenceRewriteResult ? _result as SentenceRewriteResult : null;
  VocabularyResult? get vocabularyResult =>
      _result is VocabularyResult ? _result as VocabularyResult : null;
  ToneResult? get toneResult => _result is ToneResult ? _result as ToneResult : null;

  int get characterCount => originalController.text.length;

  int get wordCount {
    final text = originalController.text.trim();
    if (text.isEmpty) return 0;
    return text.split(RegExp(r'\s+')).length;
  }

  List<String> get sentences {
    final text = originalController.text.trim();
    if (text.isEmpty) return const <String>[];
    final parts = text.split(RegExp(r'(?<=[.!?])\s+'));
    final values = parts
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    return values.isEmpty ? <String>[text] : values;
  }

  bool get canRun =>
      !_isLoading &&
      originalController.text.trim().isNotEmpty &&
      originalController.text.length <= maxCharacters;

  bool get canCompare =>
      !_isComparing &&
      originalController.text.trim().isNotEmpty &&
      revisedController.text.trim().isNotEmpty;

  void setTool(String value) {
    if (!tools.contains(value) || value == _tool) return;
    _tool = value;
    _resetResult();
    if (value == 'Sentences') {
      final options = sentences;
      _selectedSentence = options.isEmpty ? null : options.first;
    }
    _notify();
  }

  void setTone(String value) {
    if (!tones.contains(value) || value == _tone) return;
    _tone = value;
    _resetResult();
    _notify();
  }

  void setDepth(String value) {
    if (!depths.contains(value) || value == _depth) return;
    _depth = value;
    _resetResult();
    _notify();
  }

  void selectSentence(String value) {
    if (!sentences.contains(value)) return;
    _selectedSentence = value;
    _resetResult();
    _notify();
  }

  void handleInputChanged() {
    if (_selectedSentence != null && !sentences.contains(_selectedSentence)) {
      final options = sentences;
      _selectedSentence = options.isEmpty ? null : options.first;
    }
    if (_result != null || _error != null || _notice != null) {
      _resetResult();
    }
    _notify();
  }

  Future<void> runTool() async {
    if (!canRun) {
      _error = originalController.text.trim().isEmpty
          ? 'Enter some text before using a writing tool.'
          : 'Text must be $maxCharacters characters or fewer.';
      _notify();
      return;
    }

    final text = originalController.text.trim();
    _isLoading = true;
    _error = null;
    _notice = null;
    _result = null;
    _notify();

    try {
      switch (_tool) {
        case 'Grammar':
          final value = await _repository.improveGrammar(text);
          _result = value;
          revisedController.text = value.text;
        case 'Summarize':
          _result = await _repository.summarize(text, _depth);
        case 'Sentences':
          final value = await _repository.rewriteSentences(
            text,
            _selectedSentence,
          );
          _result = value;
          _selectedSentence = value.sentence;
          revisedController.text = value.passage;
        case 'Vocabulary':
          final value = await _repository.enhanceVocabulary(text, _tone);
          _result = value;
          revisedController.text = value.text;
        case 'Tone':
          final value = await _repository.adjustTone(text, _tone);
          _result = value;
          revisedController.text = value.text;
        case 'Compare':
          await runComparison();
      }
      _notice = _warningsForResult(_result);
    } on Failure catch (failure) {
      _error = failure.message;
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<void> runComparison() async {
    if (!canCompare) {
      _comparisonError = 'Enter text in both versions before comparing them.';
      _notify();
      return;
    }

    _isComparing = true;
    _comparisonError = null;
    _notify();

    try {
      _comparison = await _repository.compare(
        originalController.text,
        revisedController.text,
      );
    } on Failure catch (failure) {
      _comparison = null;
      _comparisonError = failure.message;
    } finally {
      _isComparing = false;
      _notify();
    }
  }

  void useAlternative(String alternative) {
    final selected = _selectedSentence;
    final revised = revisedController.text;
    if (selected != null && selected.isNotEmpty && revised.contains(selected)) {
      revisedController.text = revised.replaceFirst(selected, alternative);
    } else {
      revisedController.text = alternative;
    }
    _comparison = null;
    _comparisonError = null;
    _notice = 'Alternative added to the revised version.';
    _notify();
  }

  void clear() {
    originalController.clear();
    revisedController.clear();
    _selectedSentence = null;
    _resetResult();
    _comparison = null;
    _comparisonError = null;
    _notify();
  }

  void _resetResult() {
    _result = null;
    _notice = null;
    _error = null;
    _comparison = null;
    _comparisonError = null;
  }

  String? _warningsForResult(Object? result) {
    final warnings = switch (result) {
      GrammarResult() => result.metadata.warnings,
      SummaryResult() => result.metadata.warnings,
      SentenceRewriteResult() => result.metadata.warnings,
      VocabularyResult() => result.metadata.warnings,
      ToneResult() => result.metadata.warnings,
      _ => const <String>[],
    };
    if (warnings.isEmpty) return null;
    return warnings.join(' ');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    originalController.dispose();
    revisedController.dispose();
    super.dispose();
  }
}
