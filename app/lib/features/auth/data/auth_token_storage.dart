import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class GuestSessionStorage {
  Future<String?> readId();
  Future<String> writeId();
  Future<void> clearId();
}

abstract class AuthTokenStorage {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<void> clearToken();
}

class InMemoryAuthTokenStorage implements AuthTokenStorage {
  String? _token;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async => _token = token;

  @override
  Future<void> clearToken() async => _token = null;
}

class InMemoryGuestSessionStorage implements GuestSessionStorage {
  String? _id;

  @override
  Future<String?> readId() async => _id;

  @override
  Future<String> writeId() async {
    _id ??= 'guest-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';
    return _id!;
  }

  @override
  Future<void> clearId() async => _id = null;
}

class SharedPreferencesGuestSessionStorage implements GuestSessionStorage {
  static const String storageKey = 'guest_session_id';

  @override
  Future<String?> readId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(storageKey);
  }

  @override
  Future<String> writeId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(storageKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final id =
        'guest-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';
    await prefs.setString(storageKey, id);
    return id;
  }

  @override
  Future<void> clearId() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
  }
}

class SecureAuthTokenStorage implements AuthTokenStorage {
  SecureAuthTokenStorage({FlutterSecureStorage? storage, this.key = defaultKey})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String defaultKey = 'auth_token';

  final FlutterSecureStorage _storage;
  final String key;

  @override
  Future<String?> readToken() => _storage.read(key: key);

  @override
  Future<void> writeToken(String token) => _storage.write(key: key, value: token);

  @override
  Future<void> clearToken() => _storage.delete(key: key);
}
