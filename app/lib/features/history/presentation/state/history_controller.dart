import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/error/failure.dart';

import '../../../auth/presentation/state/auth_controller.dart';
import '../../data/history_repository.dart';
import '../../domain/history_item.dart';

abstract class HistoryLocalStorage {
  Future<List<HistoryItem>> load(String scope);
  Future<void> save(String scope, List<HistoryItem> items);
}

class SharedPreferencesHistoryLocalStorage implements HistoryLocalStorage {
  static const String storageKey = 'history_local_v1';

  @override
  Future<List<HistoryItem>> load(String scope) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList('${storageKey}_$scope') ?? const <String>[];
      return stored
          .map((value) => HistoryItem.fromJson(jsonDecode(value) as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return <HistoryItem>[];
    }
  }

  @override
  Future<void> save(String scope, List<HistoryItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      '${storageKey}_$scope',
      items.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }
}

enum HistoryStatus { idle, loading, ready, error }


class HistoryController extends ChangeNotifier {
  HistoryController({
    HistoryRepository? repository,
    HistoryLocalStorage? localStorage,
    this.auth,
  })  : _repository = repository ?? HistoryRepository(),
        _localStorage = localStorage ?? SharedPreferencesHistoryLocalStorage() {
    auth?.addListener(_handleAuthChanged);
  }


  final HistoryRepository _repository;
  final HistoryLocalStorage _localStorage;
  final AuthController? auth;
  final List<HistoryItem> _items = <HistoryItem>[];
  final List<HistoryItem> _allLocalItems = <HistoryItem>[];


  String _query = '';
  String _modeFilter = 'All modes';
  bool? _savedFilter;
  HistoryStatus _status = HistoryStatus.idle;
  String? _error;
  String? _loadedToken;
  String _loadedSessionKey = '';
  int _loadGeneration = 0;

  bool _disposed = false;


  List<HistoryItem> get items => List<HistoryItem>.unmodifiable(_items);
  String get query => _query;
  String get modeFilter => _modeFilter;
  bool? get savedFilter => _savedFilter;
  HistoryStatus get status => _status;
  String? get error => _error;
  bool get isLoading => _status == HistoryStatus.loading;
  bool get isAuthenticated => auth?.isAuthenticated ?? false;
  bool get isGuest => auth?.isGuest ?? false;


  List<HistoryItem> get filteredItems {
    final needle = _query.trim().toLowerCase();
    return _items.where((item) {
      final matchesQuery = needle.isEmpty ||
          item.originalText.toLowerCase().contains(needle) ||
          item.rewrittenText.toLowerCase().contains(needle);
      final matchesMode = _modeFilter == 'All modes' ||
          item.mode.toLowerCase() == _modeFilter.toLowerCase();
      final matchesSaved = _savedFilter == null || item.isSaved == _savedFilter;
      return matchesQuery && matchesMode && matchesSaved;
    }).toList();
  }

  void setQuery(String value) {
    if (value == _query) return;
    _query = value;
    unawaited(load());
    _notify();
  }

  void setModeFilter(String value) {
    if (value == _modeFilter) return;
    _modeFilter = value;
    unawaited(load());
    _notify();
  }

  void setSavedFilter(bool? value) {
    if (value == _savedFilter) return;
    _savedFilter = value;
    unawaited(load());
    _notify();
  }

  void addItem(HistoryItem item) {
    if (isGuest) {
      _allLocalItems.insert(0, item);
      _refreshGuestView();
    } else {
      _items.insert(0, item);
    }
    _status = HistoryStatus.ready;
    unawaited(_persistLocal());
    _notify();
  }


  Future<void> refresh() => load();

  Future<void> load() async {
    if (isGuest) {
      final generation = ++_loadGeneration;
      _status = HistoryStatus.loading;
      _error = null;
      _notify();
      final stored = await _localStorage.load(auth!.sessionKey);
      if (generation != _loadGeneration || _disposed) return;
      _allLocalItems
        ..clear()
        ..addAll(stored);
      _refreshGuestView();
      _status = HistoryStatus.ready;
      _loadedSessionKey = auth!.sessionKey;
      _notify();
      return;
    }

    if (!isAuthenticated) {
      _loadedSessionKey = '';
      _status = _items.isEmpty ? HistoryStatus.idle : HistoryStatus.ready;
      _error = null;
      _notify();
      return;
    }

    final generation = ++_loadGeneration;

    _status = HistoryStatus.loading;
    _error = null;
    _notify();

    try {
      final result = await _repository.load(
        query: _query,
        mode: _modeFilter == 'All modes' ? null : _modeFilter.toLowerCase(),
        saved: _savedFilter,
      );
      if (generation != _loadGeneration || _disposed) return;
      _items
        ..clear()
        ..addAll(result.items);
      _status = HistoryStatus.ready;
      _loadedSessionKey = auth?.sessionKey ?? '';
    } on Failure catch (failure) {

      if (generation != _loadGeneration || _disposed) return;
      _error = failure.message;
      _status = HistoryStatus.error;
    } finally {
      if (generation == _loadGeneration) _notify();
    }
  }

  Future<void> deleteItem(String id) async {
    try {
      if (isAuthenticated) await _repository.delete(id);
      _allLocalItems.removeWhere((item) => item.id == id);
      _items.removeWhere((item) => item.id == id);
      await _persistLocal();
      _error = null;

      _status = _items.isEmpty ? HistoryStatus.ready : _status;
      _notify();
    } on Failure catch (failure) {
      _error = failure.message;
      _status = HistoryStatus.error;
      _notify();
    }
  }

  Future<void> clearAll() async {
    try {
      if (isAuthenticated) await _repository.clearAll();
      _allLocalItems.clear();
      _items.clear();
      await _persistLocal();
      _error = null;

      _status = HistoryStatus.ready;
      _notify();
    } on Failure catch (failure) {
      _error = failure.message;
      _status = HistoryStatus.error;
      _notify();
    }
  }

  Future<void> setSaved(String id, bool value) async {
    try {
      final updated = isAuthenticated
          ? await _repository.setSaved(id, value)
          : _localItem(id)?.copyWith(isSaved: value);
      final index = _items.indexWhere((item) => item.id == id);
      if (index != -1 && updated != null) _items[index] = updated;
      final localIndex = _allLocalItems.indexWhere((item) => item.id == id);
      if (localIndex != -1 && updated != null) {
        _allLocalItems[localIndex] = updated;
      }
      await _persistLocal();

      _error = null;

      _notify();
    } on Failure catch (failure) {
      _error = failure.message;
      _status = HistoryStatus.error;
      _notify();
    }
  }

  Future<void> toggleSaved(HistoryItem item) =>
      setSaved(item.id, !item.isSaved);

  Future<void> _persistLocal() async {
    if (!isGuest) return;
    await _localStorage.save(auth!.sessionKey, _allLocalItems);
  }

  void _refreshGuestView() {
    final needle = _query.trim().toLowerCase();
    _items
      ..clear()
      ..addAll(_allLocalItems.where((item) =>
          needle.isEmpty ||
          item.originalText.toLowerCase().contains(needle) ||
          item.rewrittenText.toLowerCase().contains(needle)));
    if (_modeFilter != 'All modes') {
      _items.removeWhere(
        (item) => item.mode.toLowerCase() != _modeFilter.toLowerCase(),
      );
    }
    if (_savedFilter != null) {
      _items.removeWhere((item) => item.isSaved != _savedFilter);
    }
  }

  HistoryItem? _localItem(String id) {
    if (isGuest) {
      for (final item in _allLocalItems) {
        if (item.id == id) return item;
      }
      return null;
    }

    for (final item in _items) {

      if (item.id == id) return item;
    }
    return null;
  }

  void _handleAuthChanged() {
    final token = auth?.token;
    final sessionKey = auth?.sessionKey ?? '';
    if (!isAuthenticated && !isGuest) {
      _loadedToken = null;
      _loadedSessionKey = '';
      _allLocalItems.clear();
      _items.clear();
      _status = HistoryStatus.idle;
      _notify();
      return;
    }
    if (isGuest) {
      if (sessionKey == _loadedSessionKey) return;
      _loadedToken = null;
      _items.clear();
      unawaited(load());
      return;
    }
    if (token == _loadedToken) return;
    _loadedToken = token;
    _loadedSessionKey = sessionKey;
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

