class AuthTokenHolder {
  String? _token;
  Future<void> Function()? onUnauthorized;

  String? get token => _token;

  void setToken(String? token) => _token = token;

  Future<void> handleUnauthorized() async {
    final handler = onUnauthorized;
    if (handler != null) await handler();
  }
}
