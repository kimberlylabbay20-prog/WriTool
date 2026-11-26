import 'package:flutter/material.dart';


import '../../../../core/error/failure.dart';
import '../../../../core/network/auth_token_holder.dart';
import '../../data/auth_repository.dart';
import '../../data/auth_token_storage.dart';
import '../../domain/auth_session.dart';

enum AuthStatus { unknown, checking, authenticated, guest, unauthenticated }


class AuthController extends ChangeNotifier {
  AuthController({
    AuthRepository? repository,
    AuthTokenStorage? storage,
    GuestSessionStorage? guestStorage,
    this.tokenHolder,
  })  : _repository = repository ?? RemoteAuthRepository(),
        _storage = storage ?? InMemoryAuthTokenStorage(),
        _guestStorage = guestStorage ?? InMemoryGuestSessionStorage() {
    tokenHolder?.onUnauthorized = handleUnauthorized;
  }

  final AuthRepository _repository;
  final AuthTokenStorage _storage;
  final GuestSessionStorage _guestStorage;
  final AuthTokenHolder? tokenHolder;


  AuthStatus _status = AuthStatus.unknown;
  String? _userId;
  String? _email;
  String? _token;
  String? _guestId;
  DateTime? _expiresAt;

  String? _error;
  bool _isBusy = false;
  bool _disposed = false;

  AuthStatus get status => _status;
  String? get userId => _userId;
  String? get email => _email;
  String? get token => _token;
  DateTime? get expiresAt => _expiresAt;
  String? get error => _error;
  bool get isBusy => _isBusy;
  bool get isAuthenticated => _status == AuthStatus.authenticated;
  bool get isGuest => _status == AuthStatus.guest;
  bool get canUseApp => isAuthenticated || isGuest;
  String get sessionKey => isAuthenticated
      ? 'account:${_userId ?? _email ?? ''}'
      : isGuest
          ? 'guest:$_guestId'
          : '';


  Future<void> restoreSession() async {
    if (_status == AuthStatus.checking ||
        _status == AuthStatus.authenticated ||
        _status == AuthStatus.guest) {

      return;
    }
    _status = AuthStatus.checking;
    _error = null;
    _notify();

    try {
      final token = await _storage.readToken();
      if (token == null || token.isEmpty) {
        _guestId = await _guestStorage.readId();
        if (_guestId != null && _guestId!.isNotEmpty) {
          tokenHolder?.setToken(null);
          _status = AuthStatus.guest;
        } else {
          _status = AuthStatus.unauthenticated;
        }
        _error = null;
        _notify();
        return;
      }

      _token = token;
      tokenHolder?.setToken(token);
      final user = await _repository.currentUser();
      _userId = user.id;
      _email = user.email;

      _error = null;
      _status = AuthStatus.authenticated;
      _notify();
    } on Failure catch (failure) {
      await clearSession();
      _error = failure is ServerFailure && failure.statusCode == 401
          ? 'Your session expired. Please sign in again.'
          : failure.message;
      _notify();
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) =>
      _startSession(
        () => _repository.login(email: email, password: password),
      );

  Future<bool> register({
    required String email,
    required String password,
  }) =>
      _startSession(
        () => _repository.register(email: email, password: password),
      );

  Future<void> continueAsGuest() async {
    _isBusy = true;
    _error = null;
    _notify();
    try {
      await _storage.clearToken();
      _guestId = await _guestStorage.writeId();
      tokenHolder?.setToken(null);
      _userId = null;
      _email = null;
      _token = null;
      _expiresAt = null;
      _status = AuthStatus.guest;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<void> logout() async {
    _isBusy = true;
    _error = null;
    _notify();
    String? failureMessage;
    try {
      await _repository.logout();
    } on Failure catch (failure) {
      failureMessage = failure.message;
    }
    await clearSession();
    _error = failureMessage;
    _isBusy = false;
    _notify();
  }


  Future<bool> deleteAccount() async {
    _isBusy = true;
    _error = null;
    _notify();
    try {
      await _repository.deleteAccount();
      await clearSession();
      return true;
    } on Failure catch (failure) {
      _error = failure.message;
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<void> clearSession() async {
    await _storage.clearToken();
    tokenHolder?.setToken(null);
    _userId = null;
    _email = null;
    _token = null;
    _expiresAt = null;
    _error = null;
    _status = AuthStatus.unauthenticated;
    _notify();
  }

  Future<void> handleUnauthorized() => clearSession();


  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  Future<bool> _startSession(Future<AuthSession> Function() action) async {
    _isBusy = true;
    _error = null;
    _notify();
    try {
      final session = await action();
      await _storage.writeToken(session.token);
      _userId = session.user.id;
      _email = session.user.email;
      _token = session.token;
      _expiresAt = session.expiresAt;
      tokenHolder?.setToken(session.token);
      _status = AuthStatus.authenticated;
      return true;
    } on Failure catch (failure) {
      if (failure is ServerFailure && failure.statusCode == 401) {
        await clearSession();
      }
      _error = failure.message;
      _status = AuthStatus.unauthenticated;
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    tokenHolder?.onUnauthorized = null;
    super.dispose();
  }
}

