import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/app_modules.dart';
import '../../core/navigation/app_navigation_controller.dart';
import '../../core/theme/app_spacing.dart';
import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/documents/presentation/documents_page.dart';
import '../../features/history/presentation/history_page.dart';
import '../../features/paraphrasing/presentation/paraphrasing_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/writing_tools/presentation/writing_tools_page.dart';
import '../../features/settings/presentation/state/settings_controller.dart';
import 'responsive_layout.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialModule = AppModule.dashboard});

  final AppModule initialModule;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const List<Widget> _pages = <Widget>[
    DashboardPage(),
    ParaphrasingPage(),
    DocumentsPage(),
    WritingToolsPage(),
    HistoryPage(),
    SettingsPage(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AppNavigationController>().goTo(widget.initialModule);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navigation = context.watch<AppNavigationController>();
    final settings = context.watch<SettingsController>();
    final selectedIndex = navigation.module.index;
    final content = IndexedStack(index: selectedIndex, children: _pages);

    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Image.asset(
            'assets/branding/writool_logo.png',
            fit: BoxFit.contain,
          ),
        ),
        title: Text(AppConstants.appName),
        actions: <Widget>[
          IconButton(
            tooltip: 'Change appearance',
            icon: Icon(
              settings.themeMode == ThemeMode.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: settings.cycleThemeMode,
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveLayout(
          compact: Column(
            children: <Widget>[
              Expanded(child: content),
              NavigationBar(
                selectedIndex: selectedIndex,
                height: 72,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                labelTextStyle: WidgetStateProperty.all<TextStyle>(
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                ),
                onDestinationSelected: (index) =>
                    navigation.goTo(AppModule.values[index]),
                destinations: <NavigationDestination>[
                  for (final module in AppModule.values)
                    NavigationDestination(
                      icon: Icon(module.icon),
                      label: module.compactLabel,
                      tooltip: module.label,
                    ),
                ],
              ),
            ],
          ),
          expanded: Row(
            children: <Widget>[
              NavigationRail(
                extended: true,
                selectedIndex: selectedIndex,
                onDestinationSelected: (index) =>
                    navigation.goTo(AppModule.values[index]),
                destinations: <NavigationRailDestination>[
                  for (final module in AppModule.values)
                    NavigationRailDestination(
                      icon: Icon(module.icon),
                      label: Text(module.label),
                    ),
                ],
              ),
              VerticalDivider(width: 1, thickness: 1, color: theme.dividerColor),
              Expanded(child: content),
            ],
          ),
        ),
      ),
    );
  }
}
