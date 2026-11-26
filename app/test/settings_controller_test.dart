import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:paraphrase_me/core/network/api_client.dart';
import 'package:paraphrase_me/features/auth/presentation/state/auth_controller.dart';
import 'package:paraphrase_me/features/settings/data/preferences_repository.dart';
import 'package:paraphrase_me/features/settings/domain/account_preferences.dart';
import 'package:paraphrase_me/features/settings/presentation/state/settings_controller.dart';

import 'helpers.dart';

http.Response jsonResponse(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: <String, String>{'content-type': 'application/json'},
    );

Map<String, dynamic> preferencesPayload({
  bool saveHistory = true,
  bool keepDocuments = false,
}) =>
    <String, dynamic>{
      'theme': 'system',
      'language': 'system',
      'save_history': saveHistory,
      'keep_documents': keepDocuments,
    };

void main() {
  test('loads and saves account preferences with the bearer token', () async {
    final calls = <String>[];
    final client = MockClient((request) async {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['Authorization'], 'Bearer prefs-token');
      if (request.method == 'PUT') {
        expect(
          jsonDecode(request.body),
          <String, dynamic>{
            'save_history': false,
            'keep_documents': true,
          },
        );
        return jsonResponse(preferencesPayload(saveHistory: false, keepDocuments: true));
      }
      return jsonResponse(preferencesPayload());
    });
    final repository = PreferencesRepository(
      client: ApiClient(
        client: client,
        tokenProvider: () => 'prefs-token',
      ),
    );

    final loaded = await repository.load();
    expect(loaded.saveHistory, isTrue);
    expect(loaded.keepDocuments, isFalse);

    final saved = await repository.save(
      saveHistory: false,
      keepDocuments: true,
    );
    expect(saved.saveHistory, isFalse);
    expect(saved.keepDocuments, isTrue);
    expect(calls, <String>[
      'GET /api/v1/me/preferences',
      'PUT /api/v1/me/preferences',
    ]);
  });

  test('syncs account preferences and keeps theme and language local', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'theme_mode': 'dark',
      'language': 'Español',
      'save_history': false,
      'keep_documents': false,
    });
    final repository = FakePreferencesRepository(
      preferences: const AccountPreferences(
        saveHistory: true,
        keepDocuments: false,
      ),
    );
    final controller = SettingsController(
      preferencesRepository: repository,
      auth: FakeAuthController(),
    );
    addTearDown(controller.dispose);
    await Future<void>.delayed(Duration.zero);

    expect(controller.saveHistory, isTrue);
    expect(controller.keepDocuments, isFalse);
    expect(controller.themeMode, ThemeMode.dark);
    expect(controller.language, 'Español');

    await controller.setSaveHistory(false);

    expect(repository.saveCalls, 1);
    expect(repository.preferences.saveHistory, isFalse);
    final stored = await SharedPreferences.getInstance();
    expect(stored.getBool('save_history'), isFalse);
    expect(stored.getString('theme_mode'), 'dark');
  });

  test('guest preferences are stored separately from account preferences',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'theme_mode': 'light',
      'save_history': true,
    });
    final auth = FakeAuthController(
      initialStatus: AuthStatus.guest,
      guestId: 'guest-a',
    );
    final controller = SettingsController(
      preferencesRepository: FakePreferencesRepository(),
      auth: auth,
    );
    addTearDown(controller.dispose);
    await Future<void>.delayed(Duration.zero);

    await controller.setThemeMode(ThemeMode.dark);
    await controller.setSaveHistory(false);

    final stored = await SharedPreferences.getInstance();
    expect(stored.getString('theme_mode'), 'light');
    expect(stored.getBool('save_history'), isTrue);
    expect(
      stored.getString('guest.guest:guest-a.theme_mode'),
      'dark',
    );
    expect(stored.getBool('guest.guest:guest-a.save_history'), isFalse);
  });
}
