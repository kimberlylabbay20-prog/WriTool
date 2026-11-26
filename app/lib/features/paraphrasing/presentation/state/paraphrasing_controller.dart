import 'package:flutter/material.dart';

import '../../../../core/error/failure.dart';
import '../../data/paraphrasing_repository.dart';
import '../../domain/rewrite_result.dart';

class ParaphrasingController extends ChangeNotifier {
  ParaphrasingController({
    ParaphrasingRepository? repository,
    this.onRewriteSuccess,
  }) : _repository = repository ?? ParaphrasingRepository();

  static const List<String> modes = <String>[
    'Standard',
    'Academic',
    'Simple',
    'Formal',
    'Fluent',
    'Shorter',
    'Expanded',
    'Creative',
  ];
  static const List<String> strengths = <String>['Light', 'Moderate', 'Extensive'];

  final ParaphrasingRepository _repository;
  final VoidCallback? onRewriteSuccess;
  final TextEditingController originalController = TextEditingController();

  String _mode = modes.first;
  String _strength = strengths[1];
  RewriteResult? _result;
  String? _notice;
  String? _error;
  bool _isLoading = false;
  bool _disposed = false;

  String get mode => _mode;
  String get strength => _strength;
  RewriteResult? get result => _result;
  String? get notice => _notice;
  String? get error => _error;
  bool get isLoading => _isLoading;

  int get characterCount => originalController.text.length;

  int get wordCount {
    final text = originalController.text.trim();
    if (text.isEmpty) return 0;
    return text.split(RegExp(r'\s+')).length;
  }

  bool get canRequestRewrite =>
      !_isLoading && originalController.text.trim().isNotEmpty;

  void setMode(String value) {
    if (!modes.contains(value) || value == _mode) return;
    _mode = value;
    _afterSettingsChange();
  }

  void setStrength(String value) {
    if (!strengths.contains(value) || value == _strength) return;
    _strength = value;
    _afterSettingsChange();
  }

  void _afterSettingsChange() {
    _error = null;
    _notice = _result == null
        ? null
        : 'Style changed. Rewrite again to update the result.';
    _notify();
  }

  Future<void> requestRewrite() async {
    if (!canRequestRewrite) return;
    final text = originalController.text.trim();

    _isLoading = true;
    _error = null;
    _notice = null;
    _notify();

    try {
      final result = await _repository.rewrite(
        text: text,
        mode: _mode,
        strength: _strength,
      );
      _result = result;
      if (result.warnings.isNotEmpty) {
        _notice = result.warnings.join(' ');
      }
      onRewriteSuccess?.call();
    } on Failure catch (failure) {
      _result = null;
      _error = failure.message;
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  void openText(String text, {required String mode}) {
    originalController.text = text;
    _mode = modes.contains(mode) ? mode : modes.first;
    _result = null;
    _notice = null;
    _error = null;
    _notify();
  }

  void clear() {
    originalController.clear();
    _result = null;
    _notice = null;
    _error = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    originalController.dispose();
    super.dispose();
  }
}
