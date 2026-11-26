import 'dart:async';

import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/error/failure.dart';
import '../../../auth/presentation/state/auth_controller.dart';
import '../../data/preferences_repository.dart';


class SettingsController extends ChangeNotifier {
  static const List<String> languageOptions = <String>[
    'System default',
    'English',
    'Español',
    'Filipino',
  ];

  SettingsController({PreferencesRepository? preferencesRepository, this.auth})
      : _preferencesRepository = preferencesRepository ?? PreferencesRepository() {
    auth?.addListener(_handleAuthChanged);
    _load();
    if (auth?.isAuthenticated ?? false) {
      _syncedToken = auth!.token;
      _syncFromAccount();
    }
  }

  final PreferencesRepository _preferencesRepository;
  final AuthController? auth;

  ThemeMode _themeMode = ThemeMode.system;
  String _language = languageOptions.first;
  bool _saveHistory = true;
  bool _keepDocuments = true;
  String? _preferencesError;
  String? _syncedToken;
  String _loadedSessionKey = '';
  int _remoteGeneration = 0;


  bool _disposed = false;

  ThemeMode get themeMode => _themeMode;
  String get language => _language;
  bool get saveHistory => _saveHistory;
  bool get keepDocuments => _keepDocuments;
  String? get preferencesError => _preferencesError;
  bool get isSignedIn => auth?.isAuthenticated ?? false;
  String? get accountEmail => auth?.email;

  String _storageKey(String name) =>
      auth?.isGuest ?? false ? 'guest.${auth!.sessionKey}.$name' : name;

  Locale? get locale => switch (_language) {

        'English' => const Locale('en'),
        'Español' => const Locale('es'),
        'Filipino' => const Locale('fil'),
        _ => null,
      };

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    await _persist();
  }

  Future<void> cycleThemeMode() {
    final next = switch (_themeMode) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    return setThemeMode(next);
  }

  Future<void> setLanguage(String value) async {
    _language = value;
    notifyListeners();
    await _persist();
  }

  Future<void> setSaveHistory(bool value) async {
    _saveHistory = value;
    notifyListeners();
    await _persist();
    await _persistToAccount();
  }

  Future<void> setKeepDocuments(bool value) async {
    _keepDocuments = value;
    notifyListeners();
    await _persist();
    await _persistToAccount();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _themeMode = _themeModeFromName(prefs.getString(_storageKey('theme_mode')));
      final storedLanguage = prefs.getString(_storageKey('language'));
      if (storedLanguage != null && languageOptions.contains(storedLanguage)) {
        _language = storedLanguage;
      }
      if (_syncedToken == null) {
        _saveHistory = prefs.getBool(_storageKey('save_history')) ?? true;
        _keepDocuments = prefs.getBool(_storageKey('keep_documents')) ?? true;
      }
    } catch (_) {
      _themeMode = ThemeMode.system;
    }
    _loadedSessionKey = auth?.sessionKey ?? '';
    _notify();
  }


  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey('theme_mode'), _themeMode.name);
      await prefs.setString(_storageKey('language'), _language);
      await prefs.setBool(_storageKey('save_history'), _saveHistory);
      await prefs.setBool(_storageKey('keep_documents'), _keepDocuments);

    } catch (_) {
      return;
    }
  }

  Future<void> _syncFromAccount() async {
    if (!(auth?.isAuthenticated ?? false)) return;
    final generation = ++_remoteGeneration;

    try {
      final preferences = await _preferencesRepository.load();
      if (generation != _remoteGeneration || _disposed) return;

      _preferencesError = null;
      _saveHistory = preferences.saveHistory;
      _keepDocuments = preferences.keepDocuments;
      await _persist();
      _notify();
    } on Failure catch (failure) {
      if (generation != _remoteGeneration || _disposed) return;

      _preferencesError = failure.message;
      _notify();
    }
  }

  Future<void> _persistToAccount() async {
    if (!(auth?.isAuthenticated ?? false)) return;
    try {
      final updated = await _preferencesRepository.save(
        saveHistory: _saveHistory,
        keepDocuments: _keepDocuments,
      );
      if (_disposed) return;
      _saveHistory = updated.saveHistory;
      _keepDocuments = updated.keepDocuments;
      _preferencesError = null;
      _notify();
    } on Failure catch (failure) {
      if (_disposed) return;
      _preferencesError = failure.message;
      _notify();
    }
  }

  void _handleAuthChanged() {
    final sessionKey = auth?.sessionKey ?? '';
    if (auth?.isGuest ?? false) {
      _syncedToken = null;
      if (sessionKey == _loadedSessionKey) return;
      unawaited(_load());
      return;
    }
    if (!(auth?.isAuthenticated ?? false)) {
      _syncedToken = null;
      _loadedSessionKey = '';
      return;
    }
    final token = auth!.token;
    if (token == _syncedToken) return;
    _syncedToken = token;
    _loadedSessionKey = sessionKey;
    _syncFromAccount();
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

  ThemeMode _themeModeFromName(String? name) => switch (name) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
}

