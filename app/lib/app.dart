import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/navigation/app_navigation_controller.dart';
import 'core/network/api_client.dart';
import 'core/network/auth_token_holder.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/auth_token_storage.dart';
import 'features/auth/presentation/auth_page.dart';
import 'features/auth/presentation/state/auth_controller.dart';
import 'features/documents/data/documents_repository.dart';
import 'features/documents/data/documents_storage.dart';
import 'features/documents/presentation/state/documents_controller.dart';
import 'features/history/data/history_repository.dart';
import 'features/history/presentation/state/history_controller.dart';
import 'features/paraphrasing/data/paraphrasing_repository.dart';
import 'features/paraphrasing/presentation/state/paraphrasing_controller.dart';
import 'features/settings/data/preferences_repository.dart';
import 'features/settings/presentation/state/settings_controller.dart';
import 'features/writing_tools/data/writing_tools_repository.dart';
import 'features/writing_tools/presentation/state/writing_tools_controller.dart';

class ParaphraseMeApp extends StatelessWidget {
  const ParaphraseMeApp({
    super.key,
    this.paraphrasingRepository,
    this.writingToolsRepository,
    this.authController,
    this.authRepository,
    this.tokenStorage,
    this.guestStorage,
    this.apiClient,
    this.historyRepository,
    this.preferencesRepository,
    this.documentsStorage,
  });

  final ParaphrasingRepository? paraphrasingRepository;
  final WritingToolsRepository? writingToolsRepository;
  final AuthController? authController;
  final AuthRepository? authRepository;
  final AuthTokenStorage? tokenStorage;
  final GuestSessionStorage? guestStorage;
  final ApiClient? apiClient;
  final HistoryRepository? historyRepository;
  final PreferencesRepository? preferencesRepository;
  final DocumentsStorage? documentsStorage;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthTokenHolder>(create: (_) => AuthTokenHolder()),
        Provider<ApiClient>(
          create: (context) =>
              apiClient ??
              ApiClient(
                tokenProvider: () => context.read<AuthTokenHolder>().token,
                onUnauthorized: () =>
                    context.read<AuthTokenHolder>().handleUnauthorized(),
              ),
        ),
        Provider<AuthRepository>(
          create: (context) =>
              authRepository ?? RemoteAuthRepository(client: context.read<ApiClient>()),
        ),
        ChangeNotifierProvider<AuthController>(
          create: (context) =>
              authController ??
              AuthController(
                repository: context.read<AuthRepository>(),
                storage: tokenStorage ?? SecureAuthTokenStorage(),
                guestStorage: guestStorage ?? SharedPreferencesGuestSessionStorage(),
                tokenHolder: context.read<AuthTokenHolder>(),
              ),
        ),
        Provider<HistoryRepository>(
          create: (context) =>
              historyRepository ?? HistoryRepository(client: context.read<ApiClient>()),
        ),
        Provider<PreferencesRepository>(
          create: (context) => preferencesRepository ??
              PreferencesRepository(client: context.read<ApiClient>()),
        ),
        ChangeNotifierProvider<SettingsController>(
          create: (context) => SettingsController(
            preferencesRepository: context.read<PreferencesRepository>(),
            auth: context.read<AuthController>(),
          ),
        ),
        ChangeNotifierProvider(create: (_) => AppNavigationController()),
        Provider(
          create: (context) => DocumentsRepository(client: context.read<ApiClient>()),
        ),
        ChangeNotifierProvider(
          create: (context) => DocumentsController(
            repository: context.read<DocumentsRepository>(),
            storage: documentsStorage ?? SharedPreferencesDocumentsStorage(),
            auth: context.read<AuthController>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => HistoryController(
            repository: context.read<HistoryRepository>(),
            auth: context.read<AuthController>(),
          ),
        ),
        Provider<ParaphrasingRepository>(
          create: (context) =>
              paraphrasingRepository ?? ParaphrasingRepository(client: context.read<ApiClient>()),
        ),
        ChangeNotifierProvider(
          create: (context) => ParaphrasingController(
            repository: context.read<ParaphrasingRepository>(),
            onRewriteSuccess: () => context.read<HistoryController>().refresh(),
          ),
        ),
        Provider<WritingToolsRepository>(
          create: (providerContext) =>
              writingToolsRepository ??
              WritingToolsRepository(client: providerContext.read<ApiClient>()),
        ),
        ChangeNotifierProvider(
          create: (context) => WritingToolsController(
            repository: context.read<WritingToolsRepository>(),
          ),
        ),
      ],
      child: const AuthBootstrap(child: AppView()),
    );
  }
}

class AuthBootstrap extends StatefulWidget {
  const AuthBootstrap({super.key, required this.child});

  final Widget child;

  @override
  State<AuthBootstrap> createState() => _AuthBootstrapState();
}

class _AuthBootstrapState extends State<AuthBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthController>();
      if (auth.status == AuthStatus.unknown) auth.restoreSession();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AppView extends StatelessWidget {
  const AppView({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final auth = context.watch<AuthController>();
    final canUseApp = auth.canUseApp;

    return MaterialApp(
      key: ValueKey<AuthStatus>(auth.status),
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      locale: settings.locale,
      onGenerateRoute: canUseApp
          ? AppRouter.generateRoute
          : (RouteSettings routeSettings) => MaterialPageRoute<dynamic>(
                settings: routeSettings,
                builder: (_) => const AuthPage(),
              ),
    );
  }
}
