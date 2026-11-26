import 'package:flutter/material.dart';

import '../../shared/layouts/app_shell.dart';
import '../constants/app_modules.dart';

class AppRoutes {
  const AppRoutes._();

  static const String dashboard = '/';
  static const String paraphrasing = '/paraphrasing';
  static const String documents = '/documents';
  static const String writingTools = '/writing-tools';
  static const String history = '/history';
  static const String settings = '/settings';
}

class AppRouter {
  const AppRouter._();

  static Route<dynamic> generateRoute(RouteSettings settings) {
    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => AppShell(initialModule: _moduleFor(settings.name)),
    );
  }

  static AppModule _moduleFor(String? route) => switch (route) {
        AppRoutes.paraphrasing => AppModule.paraphrasing,
        AppRoutes.documents => AppModule.documents,
        AppRoutes.writingTools => AppModule.writingTools,
        AppRoutes.history => AppModule.history,
        AppRoutes.settings => AppModule.settings,
        _ => AppModule.dashboard,
      };
}
