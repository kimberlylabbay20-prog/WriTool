import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_spacing.dart';
import '../../auth/presentation/state/auth_controller.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/section_header.dart';
import 'state/settings_controller.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final auth = context.watch<AuthController>();
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const PageHeader(
            title: 'Settings',
            subtitle: 'Theme and language stay on this device; privacy preferences sync with your account when signed in.',
          ),
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Appearance'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Theme', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.sm),
                SegmentedButton<ThemeMode>(
                  segments: const <ButtonSegment<ThemeMode>>[
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.system,
                      label: Text('System'),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.light,
                      label: Text('Light'),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                    ),
                  ],
                  selected: <ThemeMode>{settings.themeMode},
                  onSelectionChanged: (selection) =>
                      settings.setThemeMode(selection.first),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Language preferences'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Interface language', style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: settings.language,
                  items: <String>[
                    ...SettingsController.languageOptions,
                  ].map<DropdownMenuItem<String>>(
                    (value) => DropdownMenuItem<String>(
                      value: value,
                      child: Text(value),
                    ),
                  ).toList(),
                  onChanged: (value) {
                    if (value != null) settings.setLanguage(value);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Privacy'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              children: <Widget>[
                SwitchListTile(
                  title: const Text('Save rewriting history'),
                  subtitle: const Text(
                    'Saved to your account when signed in. Results stay until you delete them or delete your account.',
                  ),
                  value: settings.saveHistory,
                  onChanged: settings.setSaveHistory,
                ),
                const Divider(),
                SwitchListTile(
                  title: const Text('Remember imported documents'),
                  subtitle: const Text(
                    'Document names stay on this device; imported document files are never stored.',
                  ),
                  value: settings.keepDocuments,
                  onChanged: settings.setKeepDocuments,
                ),
                if (settings.preferencesError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Text(
                      settings.preferencesError!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
          if (settings.isSignedIn) ...<Widget>[
            const SizedBox(height: AppSpacing.xl),
            const SectionHeader(title: 'Account'),
            const SizedBox(height: AppSpacing.sm),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ListTile(
                    key: const Key('account-email'),
                    leading: const Icon(Icons.email_outlined),
                    title: Text(settings.accountEmail ?? 'Signed in'),
                    subtitle: const Text('Results are saved to this account.'),
                  ),
                  const Divider(),
                  ListTile(
                    key: const Key('logout-button'),
                    leading: const Icon(Icons.logout_outlined),
                    title: const Text('Log out'),
                    onTap: () => auth.logout(),
                  ),
                  ListTile(
                    key: const Key('delete-account-button'),
                    leading: Icon(
                      Icons.delete_forever_outlined,
                      color: theme.colorScheme.error,
                    ),
                    title: Text(
                      'Delete account',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    onTap: () => _confirmDelete(context, auth),
                  ),
                  if (auth.error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                      child: Text(
                        auth.error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: 'About ${AppConstants.appName}'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              children: <Widget>[
                Image.asset(
                  'assets/branding/writool_logo.png',
                  width: 64,
                  height: 64,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: AppSpacing.md),
                _InfoRow(label: 'Name', value: AppConstants.appName),
                const Divider(),
                _InfoRow(label: 'Version', value: AppConstants.version),
                const Divider(),
                _InfoRow(label: 'Platform', value: _platformName()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _platformName() => switch (defaultTargetPlatform) {
        TargetPlatform.windows => 'Windows',
        TargetPlatform.android => 'Android',
        TargetPlatform.linux => 'Linux',
        TargetPlatform.macOS => 'macOS',
        TargetPlatform.iOS => 'iOS',
        TargetPlatform.fuchsia => 'Fuchsia',
      };

  Future<void> _confirmDelete(BuildContext context, AuthController auth) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This permanently deletes your account, saved results, and preferences. '
          'Imported document files are never stored. This cannot be undone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (approved == true) await auth.deleteAccount();
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ],
    );
  }
}
