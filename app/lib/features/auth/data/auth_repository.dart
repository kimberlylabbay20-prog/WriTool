import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/network/api_client.dart';
import '../domain/auth_session.dart';

abstract class AuthRepository {
  Future<AuthSession> register({required String email, required String password});
  Future<AuthSession> login({required String email, required String password});
  Future<AuthUser> currentUser();
  Future<void> logout();
  Future<void> deleteAccount();
}

class RemoteAuthRepository implements AuthRepository {
  RemoteAuthRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  @override
  Future<AuthSession> register({
    required String email,
    required String password,
  }) =>
      _authenticate('/auth/register', email: email, password: password);

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) =>
      _authenticate('/auth/login', email: email, password: password);

  @override
  Future<AuthUser> currentUser() async {
    final response = await _client.get('/me');
    return _decodeUser(response.body);
  }

  @override
  Future<void> logout() async {
    await _client.postJson('/auth/logout', body: jsonEncode(<String, dynamic>{}));
  }

  @override
  Future<void> deleteAccount() async {
    await _client.delete('/me');
  }

  Future<AuthSession> _authenticate(
    String path, {
    required String email,
    required String password,
  }) async {
    final response = await _client.postJson(
      path,
      body: jsonEncode(<String, String>{
        'email': email.trim(),
        'password': password,
      }),
    );
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ServerFailure('The server returned an unexpected response.');
      }
      final session = AuthSession.fromJson(decoded);
      if (session.token.isEmpty) {
        throw const ServerFailure('The server did not return a session token.');
      }
      return session;
    } on FormatException {
      throw const ServerFailure('The server returned an unreadable response.');
    }
  }

  AuthUser _decodeUser(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const ServerFailure('The server returned an unexpected response.');
      }
      return AuthUser.fromJson(decoded);
    } on FormatException {
      throw const ServerFailure('The server returned an unreadable response.');
    }
  }
}
