import 'package:flutter/material.dart';

import 'package:paraphrase_me/app.dart';
import 'package:paraphrase_me/core/error/failure.dart';
import 'package:paraphrase_me/features/auth/data/auth_repository.dart';
import 'package:paraphrase_me/features/auth/data/auth_token_storage.dart';
import 'package:paraphrase_me/features/auth/domain/auth_session.dart';
import 'package:paraphrase_me/features/auth/presentation/state/auth_controller.dart';
import 'package:paraphrase_me/features/documents/data/documents_storage.dart';
import 'package:paraphrase_me/features/documents/domain/document_item.dart';
import 'package:paraphrase_me/features/history/data/history_repository.dart';
import 'package:paraphrase_me/features/history/domain/history_item.dart';
import 'package:paraphrase_me/features/paraphrasing/data/paraphrasing_repository.dart';
import 'package:paraphrase_me/features/settings/data/preferences_repository.dart';
import 'package:paraphrase_me/features/settings/domain/account_preferences.dart';
import 'package:paraphrase_me/features/writing_tools/data/writing_tools_repository.dart';

AuthSession sampleSession({String token = 'test-token'}) => AuthSession(
      token: token,
      tokenType: 'bearer',
      expiresAt: DateTime.parse('2026-12-01T00:00:00Z'),
      user: AuthUser(
        id: 'user-1',
        email: 'student@example.com',
        createdAt: DateTime.parse('2026-01-01T00:00:00Z'),
      ),
    );

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.session, this.failure});

  final AuthSession? session;
  final Failure? failure;
  String? lastEmail;
  String? lastPassword;
  int logoutCalls = 0;
  int deleteCalls = 0;

  @override
  Future<AuthSession> register({
    required String email,
    required String password,
  }) async {
    lastEmail = email;
    lastPassword = password;
    if (failure != null) throw failure!;
    return session ?? sampleSession();
  }

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) =>
      register(email: email, password: password);

  @override
  Future<AuthUser> currentUser() async {
    if (failure != null) throw failure!;
    return (session ?? sampleSession()).user;
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
  }

  @override
  Future<void> deleteAccount() async {
    deleteCalls++;
  }
}

class FakeAuthController extends AuthController {
  FakeAuthController({
    AuthStatus initialStatus = AuthStatus.authenticated,
    String? email,
    String? token,
    String? guestId,
  })  : _status = initialStatus,
        _guestId = guestId ?? (initialStatus == AuthStatus.guest ? 'guest-1' : null),
        _email = email ?? (initialStatus == AuthStatus.authenticated
            ? 'student@example.com'
            : null),
        _token = token ?? (initialStatus == AuthStatus.authenticated
            ? 'test-token'
            : null),
        super(
          repository: FakeAuthRepository(),
          storage: InMemoryAuthTokenStorage(),
        );

  AuthStatus _status;
  String? _email;
  String? _token;
  String? _guestId;
  int logoutCalls = 0;
  int deleteCalls = 0;

  @override
  AuthStatus get status => _status;

  @override
  bool get isAuthenticated => _status == AuthStatus.authenticated;

  @override
  bool get isGuest => _status == AuthStatus.guest;

  @override
  bool get canUseApp => isAuthenticated || isGuest;

  @override
  String get sessionKey => isGuest ? 'guest:$_guestId' : 'account:${_email ?? 'user'}';

  @override
  String? get email => _email;

  @override
  String? get token => _token;

  @override
  Future<void> restoreSession() async {}

  @override
  Future<bool> login({
    required String email,
    required String password,
  }) async {
    _status = AuthStatus.authenticated;
    _email = email;
    _token = 'test-token';
    notifyListeners();
    return true;
  }

  @override
  Future<void> continueAsGuest() async {
    _status = AuthStatus.guest;
    _email = null;
    _token = null;
    _guestId ??= 'guest-1';
    notifyListeners();
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
    _unauthenticate();
  }

  @override
  Future<bool> deleteAccount() async {
    deleteCalls++;
    _unauthenticate();
    return true;
  }

  void _unauthenticate() {
    _status = AuthStatus.unauthenticated;
    _email = null;
    _token = null;
    notifyListeners();
  }
}

class FakeHistoryRepository extends HistoryRepository {
  FakeHistoryRepository({this.result}) : super(client: null);

  final HistoryResult? result;

  @override
  Future<HistoryResult> load({
    String query = '',
    String? mode,
    bool? saved,
    int limit = HistoryRepository.defaultLimit,
    int offset = 0,
  }) async =>
      result ??
      const HistoryResult(
        items: <HistoryItem>[],
        total: 0,
        limit: 100,
        offset: 0,
      );

  @override
  Future<void> delete(String id) async {}

  @override
  Future<void> clearAll() async {}

  @override
  Future<HistoryItem> setSaved(String id, bool isSaved) async {
    final item = (result?.items ?? const <HistoryItem>[]).firstWhere(
      (entry) => entry.id == id,
      orElse: () => HistoryItem(
        id: id,
        originalText: '',
        rewrittenText: '',
        mode: 'standard',
        createdAt: DateTime(2026),
      ),
    );
    return item.copyWith(isSaved: isSaved);
  }
}

class FakePreferencesRepository extends PreferencesRepository {
  FakePreferencesRepository({this.preferences = const AccountPreferences(
        saveHistory: true,
        keepDocuments: true,
      )})
      : super(client: null);

  AccountPreferences preferences;
  int saveCalls = 0;

  @override
  Future<AccountPreferences> load() async => preferences;

  @override
  Future<AccountPreferences> save({
    bool? saveHistory,
    bool? keepDocuments,
  }) async {
    saveCalls++;
    preferences = AccountPreferences(
      saveHistory: saveHistory ?? preferences.saveHistory,
      keepDocuments: keepDocuments ?? preferences.keepDocuments,
    );
    return preferences;
  }
}

class InMemoryDocumentsStorage implements DocumentsStorage {
  final Map<String, List<DocumentItem>> _scopes = <String, List<DocumentItem>>{};

  List<DocumentItem> get documents =>
      List<DocumentItem>.unmodifiable(_scopes[''] ?? const <DocumentItem>[]);

  set documents(List<DocumentItem> value) => _scopes[''] = value;

  @override
  Future<List<DocumentItem>> load({String scope = ''}) async =>
      List<DocumentItem>.unmodifiable(_scopes[scope] ?? const <DocumentItem>[]);

  @override
  Future<void> save(List<DocumentItem> documents, {String scope = ''}) async {
    _scopes[scope] = List<DocumentItem>.unmodifiable(documents);
  }
}

Widget authenticatedApp({
  AuthController? auth,
  HistoryRepository? history,
  PreferencesRepository? preferences,
  ParaphrasingRepository? paraphrasing,
  WritingToolsRepository? writingTools,
  DocumentsStorage? documentsStorage,
}) {
  return ParaphraseMeApp(
    authController: auth ?? FakeAuthController(),
    historyRepository: history ?? FakeHistoryRepository(),
    preferencesRepository: preferences ?? FakePreferencesRepository(),
    paraphrasingRepository: paraphrasing,
    writingToolsRepository: writingTools,
    documentsStorage: documentsStorage,
  );
}
