import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/error/failure.dart';
import '../../../auth/presentation/state/auth_controller.dart';
import '../../data/documents_repository.dart';
import '../../data/documents_storage.dart';
import '../../domain/document_block.dart';
import '../../domain/document_item.dart';

enum DocumentsStatus { idle, ready, error }

enum DocumentsSort { modified, name }

class DocumentsController extends ChangeNotifier {
  DocumentsController({
    DocumentsRepository? repository,
    DocumentsStorage? storage,
    this.auth,
  })  : _repository = repository ?? DocumentsRepository(),
        _storage = storage ?? SharedPreferencesDocumentsStorage() {
    auth?.addListener(_handleAuthChanged);
    load();
  }

  final DocumentsRepository _repository;
  final DocumentsStorage _storage;
  final AuthController? auth;
  List<DocumentItem> _documents = <DocumentItem>[];
  DocumentsStatus _status = DocumentsStatus.idle;
  String? _error;
  String? _notice;
  String _query = '';
  DocumentsSort _sort = DocumentsSort.modified;
  String? _selectedId;
  bool _isImporting = false;
  bool _isProcessing = false;
  bool _disposed = false;
  int _idCounter = 0;
  String _scope = '';

  List<DocumentItem> get documents => List<DocumentItem>.unmodifiable(_documents);

  List<DocumentItem> get visibleDocuments {
    final query = _query.trim().toLowerCase();
    final items = _documents
        .where((document) =>
            query.isEmpty || document.name.toLowerCase().contains(query))
        .toList();
    items.sort((left, right) => switch (_sort) {
          DocumentsSort.modified => right.modifiedAt.compareTo(left.modifiedAt),
          DocumentsSort.name => left.name.toLowerCase().compareTo(right.name.toLowerCase()),
        });
    return List<DocumentItem>.unmodifiable(items);
  }

  DocumentsStatus get status => _status;
  String? get error => _error;
  String? get notice => _notice;
  String get query => _query;
  DocumentsSort get sort => _sort;
  bool get isImporting => _isImporting;
  bool get isProcessing => _isProcessing;

  String get _storageScope =>
      auth != null && auth!.isGuest ? auth!.sessionKey : '';

  DocumentItem? get selected {
    for (final document in _documents) {
      if (document.id == _selectedId) return document;
    }
    return null;
  }

  Future<void> load() async {
    _scope = _storageScope;
    try {
      final stored = await _storage.load(scope: _scope);
      if (_disposed) return;
      _documents = List<DocumentItem>.from(stored)
        ..sort((left, right) => right.modifiedAt.compareTo(left.modifiedAt));
      _selectedId = _documents.isEmpty ? null : _documents.first.id;
      _status = _documents.isEmpty ? DocumentsStatus.idle : DocumentsStatus.ready;
    } catch (_) {
      _error = 'Saved documents could not be loaded on this device.';
      _status = DocumentsStatus.error;
    }
    _notify();
  }

  Future<void> importFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const <String>['txt', 'docx'],
    );
    if (result == null || result.files.isEmpty) return;

    _isImporting = true;
    _error = null;
    _notice = null;
    notifyListeners();

    try {
      for (final picked in result.files) {
        final path = picked.path;
        if (path == null) continue;
        await addImportedDocument(
          path: path,
          filename: picked.name,
          sizeBytes: picked.size,
        );
      }
      _status = _documents.isEmpty ? DocumentsStatus.idle : DocumentsStatus.ready;
    } on Failure catch (failure) {
      _error = failure.message;
      _status = _documents.isEmpty ? DocumentsStatus.error : DocumentsStatus.ready;
    } catch (_) {
      _error = 'One or more files could not be imported.';
      _status = _documents.isEmpty ? DocumentsStatus.error : DocumentsStatus.ready;
    } finally {
      _isImporting = false;
      notifyListeners();
    }
  }

  Future<bool> addImportedDocument({
    required String path,
    required String filename,
    required int sizeBytes,
  }) async {
    final existing = _documentAt(path: path, name: filename);
    if (existing != null) {
      _selectedId = existing.id;
      _notice = 'That document is already in the Document Center.';
      _notify();
      return true;
    }

    _isImporting = true;
    _error = null;
    _notice = null;
    _notify();

    try {
      final payload = await _repository.importFile(
        path: path,
        filename: filename,
      );
      final now = DateTime.now();
      final item = DocumentItem(
        id: _newId(),
        name: payload.filename,
        path: path,
        format: _formatFrom(payload.format),
        sizeBytes: sizeBytes,
        importedAt: now,
        updatedAt: now,
        blocks: payload.blocks,
        warnings: payload.warnings,
        failedChunks: payload.failedChunks,
        source: DocumentSource.imported,
      );
      final saved = await _insert(item);
      if (saved) _notice = 'Document added to the Document Center.';
      return saved;
    } on Failure catch (failure) {
      _error = failure.message;
      _status = _documents.isEmpty ? DocumentsStatus.error : DocumentsStatus.ready;
      _notify();
      return false;
    } catch (_) {
      _error = 'One or more files could not be imported.';
      _status = _documents.isEmpty ? DocumentsStatus.error : DocumentsStatus.ready;
      _notify();
      return false;
    } finally {
      _isImporting = false;
      _notify();
    }
  }

  Future<bool> createDocument({
    required String name,
    required String text,
    DocumentFormat format = DocumentFormat.txt,
  }) async {
    final title = name.trim();
    final body = text.trim();
    if (title.isEmpty || body.isEmpty) {
      _error = 'Add a name and some text to create a document.';
      _notify();
      return false;
    }

    final duplicate = _documentAt(name: title, previewText: body);
    if (duplicate != null) {
      _selectedId = duplicate.id;
      _notice = 'That document already exists in the Document Center.';
      _notify();
      return true;
    }

    final now = DateTime.now();
    final blocks = body
        .split(RegExp(r'\n\s*\n'))
        .map((part) => DocumentBlock(text: part.trim()))
        .where((block) => block.text.isNotEmpty)
        .toList();
    final item = DocumentItem(
      id: _newId(),
      name: title,
      path: '',
      format: format,
      sizeBytes: utf8.encode(body).length,
      importedAt: now,
      updatedAt: now,
      blocks: blocks,
      source: DocumentSource.created,
    );
    final saved = await _insert(item);
    if (saved) _notice = 'Document saved in the Document Center.';
    return saved;
  }

  Future<bool> processSelected({
    required String mode,
    required String strength,
  }) async {
    final document = selected;
    if (document == null || !document.hasPreview) return false;
    final originalPath = _originalPathOf(document);
    if (originalPath.isEmpty) {
      _error = 'The original file is no longer available on this device.';
      _notify();
      return false;
    }

    _isProcessing = true;
    _error = null;
    _notice = null;
    notifyListeners();

    try {
      final payload = await _repository.processFile(
        path: originalPath,
        filename: document.name,
        mode: mode,
        strength: strength,
      );
      final rootId = _rootIdOf(document);
      final revisedText = payload.previewText;
      final existingRevision = _documentAt(
        sourceId: rootId,
        previewText: revisedText,
      );
      final now = DateTime.now();
      final bool saved;
      if (existingRevision != null) {
        final index = _documents.indexWhere((item) => item.id == existingRevision.id);
        saved = await _replaceAt(
          index,
          existingRevision.copyWith(
            blocks: payload.blocks,
            warnings: payload.warnings,
            failedChunks: payload.failedChunks,
            isProcessed: true,
            updatedAt: now,
          ),
        );
      } else {
        saved = await _insert(DocumentItem(
          id: _newId(),
          name: _revisionName(document.name),
          path: '',
          format: document.format,
          sizeBytes: utf8.encode(revisedText).length,
          importedAt: now,
          updatedAt: now,
          blocks: payload.blocks,
          warnings: payload.warnings,
          failedChunks: payload.failedChunks,
          isProcessed: true,
          source: DocumentSource.revised,
          sourceId: rootId,
        ));
      }
      if (saved) _notice = 'Revised copy saved in the Document Center.';
      return saved;
    } on Failure catch (failure) {
      _error = failure.message;
      _status = DocumentsStatus.error;
      _notify();
      return false;
    } catch (_) {
      _error = 'The document could not be processed.';
      _status = DocumentsStatus.error;
      _notify();
      return false;
    } finally {
      _isProcessing = false;
      _notify();
    }
  }

  Future<String?> exportSelected(String directory, DocumentFormat format) async {
    final document = selected;
    if (document == null || !document.hasPreview) return null;

    try {
      final bytes = await _repository.exportFile(
        filename: document.name,
        format: format,
        blocks: document.blocks,
      );
      final baseName = document.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      final target =
          '$directory${Platform.pathSeparator}${baseName}_rewritten.${format.name}';
      await File(target).writeAsBytes(bytes);
      _error = null;
      return target;
    } on Failure catch (failure) {
      _error = failure.message;
      _status = DocumentsStatus.error;
      notifyListeners();
      return null;
    } catch (_) {
      _error = 'The document could not be exported.';
      _status = DocumentsStatus.error;
      notifyListeners();
      return null;
    }
  }

  void selectDocument(String id) {
    if (id == _selectedId) return;
    _selectedId = id;
    _notify();
  }

  Future<bool> renameDocument(String id, String name) async {
    final title = name.trim();
    if (title.isEmpty) {
      _error = 'Enter a name for this document.';
      _notify();
      return false;
    }
    final index = _documents.indexWhere((item) => item.id == id);
    if (index == -1) return false;
    final duplicate = _documents.any((item) =>
        item.id != id && item.name.toLowerCase() == title.toLowerCase());
    if (duplicate) {
      _error = 'A document with that name already exists.';
      _notify();
      return false;
    }
    final saved = await _replaceAt(
      index,
      _documents[index].copyWith(name: title, updatedAt: DateTime.now()),
    );
    if (saved) _notice = 'Document renamed.';
    return saved;
  }

  Future<bool> removeDocument(String id) async {
    final index = _documents.indexWhere((item) => item.id == id);
    if (index == -1) return false;
    final removed = _documents.removeAt(index);
    if (_selectedId == id) {
      _selectedId = _documents.isEmpty
          ? null
          : _documents[index.clamp(0, _documents.length - 1)].id;
    }
    _status = _documents.isEmpty ? DocumentsStatus.idle : DocumentsStatus.ready;
    _notify();

    try {
      await _storage.save(_documents, scope: _scope);
      _notice = 'Document removed from the Document Center.';
      _notify();
      return true;
    } catch (_) {
      _documents.insert(index, removed);
      _selectedId = removed.id;
      _error = 'The document could not be removed from this device.';
      _status = DocumentsStatus.ready;
      _notify();
      return false;
    }
  }

  void setQuery(String value) {
    _query = value;
    _notify();
  }

  void clearQuery() {
    if (_query.isEmpty) return;
    _query = '';
    _notify();
  }

  void setSort(DocumentsSort value) {
    if (_sort == value) return;
    _sort = value;
    _notify();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    if (_status == DocumentsStatus.error) {
      _status = _documents.isEmpty ? DocumentsStatus.idle : DocumentsStatus.ready;
    }
    _notify();
  }

  void clearNotice() {
    if (_notice == null) return;
    _notice = null;
    _notify();
  }

  Future<bool> _insert(DocumentItem item) async {
    _documents.insert(0, item);
    _selectedId = item.id;
    _status = DocumentsStatus.ready;
    if (await _persist()) {
      _notify();
      return true;
    }
    _documents.removeWhere((entry) => entry.id == item.id);
    if (_selectedId == item.id) _selectedId = null;
    _status = _documents.isEmpty ? DocumentsStatus.idle : DocumentsStatus.ready;
    _notify();
    return false;
  }

  Future<bool> _replaceAt(int index, DocumentItem item) async {
    if (index < 0 || index >= _documents.length) return false;
    final previous = _documents[index];
    _documents[index] = item;
    _selectedId = item.id;
    _status = DocumentsStatus.ready;
    if (await _persist()) {
      _notify();
      return true;
    }
    _documents[index] = previous;
    if (_selectedId == item.id) _selectedId = previous.id;
    _notify();
    return false;
  }

  Future<bool> _persist() async {
    try {
      await _storage.save(_documents, scope: _scope);
      return true;
    } catch (_) {
      _error = 'The document could not be saved on this device.';
      _notify();
      return false;
    }
  }

  DocumentItem? _documentAt({
    String? path,
    String? name,
    String? previewText,
    String? sourceId,
  }) {
    for (final document in _documents) {
      if (path != null && document.path != path) continue;
      if (name != null && document.name.toLowerCase() != name.toLowerCase()) {
        continue;
      }
      if (previewText != null && document.previewText != previewText) continue;
      if (sourceId != null && document.sourceId != sourceId) continue;
      return document;
    }
    return null;
  }

  String _originalPathOf(DocumentItem document) {
    var current = document;
    for (var index = 0; index < 10; index++) {
      if (current.path.isNotEmpty) return current.path;
      final sourceId = current.sourceId;
      if (sourceId == null) return '';
      final parent = _documents
          .where((item) => item.id == sourceId)
          .cast<DocumentItem?>()
          .firstOrNull;
      if (parent == null) return '';
      current = parent;
    }
    return '';
  }

  String _rootIdOf(DocumentItem document) {
    var current = document;
    for (var index = 0; index < 10; index++) {
      final sourceId = current.sourceId;
      if (sourceId == null) return current.id;
      final parent = _documents
          .where((item) => item.id == sourceId)
          .cast<DocumentItem?>()
          .firstOrNull;
      if (parent == null) return current.id;
      current = parent;
    }
    return current.id;
  }

  String _revisionName(String name) {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final extension = dot > 0 ? name.substring(dot) : '';
    var candidate = '$base (revised)$extension';
    var suffix = 2;
    while (_documents.any((item) => item.name == candidate)) {
      candidate = '$base (revised $suffix)$extension';
      suffix++;
    }
    return candidate;
  }

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';

  DocumentFormat _formatFrom(String value) =>
      value == 'docx' ? DocumentFormat.docx : DocumentFormat.txt;

  void _handleAuthChanged() {
    if (_storageScope == _scope) return;
    unawaited(load());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    auth?.removeListener(_handleAuthChanged);
    super.dispose();
  }
}
