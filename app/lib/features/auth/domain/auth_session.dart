class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.createdAt,
  });

  final String id;
  final String email;
  final DateTime createdAt;

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
        id: json['id'] as String? ?? '',
        email: json['email'] as String? ?? '',
        createdAt:
            DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.tokenType,
    required this.expiresAt,
    required this.user,
  });

  final String token;
  final String tokenType;
  final DateTime? expiresAt;
  final AuthUser user;

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        token: json['access_token'] as String? ?? '',
        tokenType: json['token_type'] as String? ?? 'bearer',
        expiresAt: DateTime.tryParse(json['expires_at'] as String? ?? ''),
        user: AuthUser.fromJson(json['user'] as Map<String, dynamic>? ?? <String, dynamic>{}),
      );
}
