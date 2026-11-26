import 'package:flutter_test/flutter_test.dart';

import 'package:paraphrase_me/core/config/app_config.dart';
import 'package:paraphrase_me/core/constants/app_constants.dart';
import 'package:paraphrase_me/core/constants/paraphrase_mode.dart';

void main() {
  test('application name is WriTool', () {
    expect(AppConstants.appName, 'WriTool');
  });

  test('all eight paraphrasing modes are defined', () {
    expect(ParaphraseMode.values, hasLength(8));
    expect(
      ParaphraseMode.values.map((mode) => mode.label).toList(),
      <String>[
        'Standard',
        'Academic',
        'Simple',
        'Formal',
        'Fluent',
        'Shorter',
        'Expanded',
        'Creative',
      ],
    );
  });

  test('client URL matches the configured environment', () {
    const explicit = String.fromEnvironment('API_BASE_URL');
    if (explicit.contains('.invalid')) {
      expect(AppConfig.configurationError, isNotNull);
      return;
    }
    final expected = switch (AppConfig.environment) {
      AppEnvironment.development => 'http://127.0.0.1:8000',
      AppEnvironment.androidEmulator => 'http://10.0.2.2:8000',
      AppEnvironment.androidDevice || AppEnvironment.production => explicit,
    };
    expect(AppConfig.configurationError, isNull);
    expect(AppConfig.apiBaseUrl, expected);
    expect(
      AppConfig.endpoint('/auth/login'),
      '$expected/api/v1/auth/login',
    );
    if (AppConfig.environment == AppEnvironment.production) {
      expect(Uri.parse(expected).scheme, 'https');
    }
  });
}
