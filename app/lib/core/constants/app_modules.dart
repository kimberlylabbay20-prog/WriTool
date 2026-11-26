import 'package:flutter/material.dart';

enum AppModule {
  dashboard,
  paraphrasing,
  documents,
  writingTools,
  history,
  settings,
}

extension AppModuleX on AppModule {
  String get label => switch (this) {
        AppModule.dashboard => 'Dashboard',
        AppModule.paraphrasing => 'Paraphrasing',
        AppModule.documents => 'Documents',
        AppModule.writingTools => 'Writing Tools',
        AppModule.history => 'History',
        AppModule.settings => 'Settings',
      };

  IconData get icon => switch (this) {
        AppModule.dashboard => Icons.dashboard_outlined,
        AppModule.paraphrasing => Icons.edit_note_outlined,
        AppModule.documents => Icons.description_outlined,
        AppModule.writingTools => Icons.auto_stories_outlined,
        AppModule.history => Icons.history_outlined,
        AppModule.settings => Icons.settings_outlined,
      };

  String get compactLabel => switch (this) {
        AppModule.dashboard => 'Home',
        AppModule.paraphrasing => 'Rewrite',
        AppModule.documents => 'Docs',
        AppModule.writingTools => 'Tools',
        AppModule.history => 'History',
        AppModule.settings => 'Settings',
      };

  String get description => switch (this) {
        AppModule.dashboard => 'Overview of your paraphrasing activity.',
        AppModule.paraphrasing => 'Rewrite text with the eight planned modes.',
        AppModule.documents => 'Import and manage DOCX and TXT files.',
        AppModule.writingTools => 'Supporting writing utilities.',
        AppModule.history => 'Review previous paraphrasing results.',
        AppModule.settings => 'Application and account preferences.',
      };
}
