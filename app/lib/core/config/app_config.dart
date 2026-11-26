import 'dart:io';

import 'package:flutter/foundation.dart';

enum AppEnvironment { development, androidEmulator, androidDevice, production }

class AppConfig {
  const AppConfig._();

  static const String apiPrefix = '/api/v1';
  static const int requestTimeoutSeconds = 10;

  static const String _explicitApiBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String _environmentName = String.fromEnvironment('APP_ENV');
  static const Set<String> _placeholderHosts = <String>{
    'api.paraphraseme.invalid',
    'your-api.example.com',
    'example.com',
  };

  static AppEnvironment get environment {
    final value = _environmentName.trim().toLowerCase();
    if (value.isEmpty) {
      if (kReleaseMode) return AppEnvironment.production;
      return Platform.isAndroid
          ? AppEnvironment.androidEmulator
          : AppEnvironment.development;
    }
    return switch (value) {
      'development' || 'dev' || 'windows' => AppEnvironment.development,
      'android-emulator' || 'emulator' => AppEnvironment.androidEmulator,
      'android-device' || 'device' => AppEnvironment.androidDevice,
      'production' || 'prod' => AppEnvironment.production,
      _ => AppEnvironment.production,
    };
  }

  static String? get configurationError {
    final explicit = _explicitApiBaseUrl.trim();
    if (explicit.isNotEmpty) {
      final uri = Uri.tryParse(explicit);
      if (uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty) {
        return 'The app server address is not valid. Check the app configuration.';
      }
      if (environment == AppEnvironment.production && uri.scheme != 'https') {
        return 'Production requires a secure app server address.';
      }
      if (_placeholderHosts.contains(uri.host.toLowerCase())) {
        return 'The app server address is still a placeholder. Check the app configuration.';
      }
      return null;
    }

    return switch (environment) {
      AppEnvironment.production =>
        'The app server address has not been configured.',
      AppEnvironment.androidDevice =>
        'Enter a reachable server address for this device.',
      _ => null,
    };
  }

  static String get apiBaseUrl {
    final error = configurationError;
    if (error != null) return '';

    final explicit = _explicitApiBaseUrl.trim();
    if (explicit.isNotEmpty) {
      return explicit.replaceFirst(RegExp(r'/+$'), '');
    }

    return switch (environment) {
      AppEnvironment.androidEmulator => 'http://10.0.2.2:8000',
      AppEnvironment.development => 'http://127.0.0.1:8000',
      _ => '',
    };
  }

  static String endpoint(String path) => '$apiBaseUrl$apiPrefix$path';
}
