import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_modules.dart';
import '../../../core/navigation/app_navigation_controller.dart';
import '../../../core/theme/app_spacing.dart';
import '../../documents/presentation/state/documents_controller.dart';
import '../../history/presentation/state/history_controller.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/section_header.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final documents = context.watch<DocumentsController>();
    final history = context.watch<HistoryController>();
    final navigation = context.read<AppNavigationController>();
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          PageHeader(
            title: '${_greeting()}, welcome to ${AppConstants.appName}',
            subtitle: 'A calm workspace for clear, confident writing.',
          ),
          const SizedBox(height: AppSpacing.lg),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Start with your text',
                    style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Choose a mode, paste your draft, and shape it in the writing workspace.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  onPressed: () =>
                      navigation.goTo(AppModule.paraphrasing),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Open writing workspace'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(
            title: 'Recent documents',
            action: TextButton(
              onPressed: () => navigation.goTo(AppModule.documents),
              child: const Text('View all'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (documents.documents.isEmpty)
            AppCard(
              child: EmptyStateView(
                compact: true,
                icon: Icons.description_outlined,
                title: 'No documents yet',
                message: 'Import a TXT or DOCX file to see it here.',
                action: OutlinedButton.icon(
                  onPressed: () => navigation.goTo(AppModule.documents),
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('Import a document'),
                ),
              ),
            )
          else
            Column(
              children: <Widget>[
                for (final document
                    in documents.documents.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: AppCard(
                      onTap: () {
                        documents.selectDocument(document.id);
                        navigation.goTo(AppModule.documents);
                      },
                      child: Row(
                        children: <Widget>[
                          Icon(
                            document.format.name == 'txt'
                                ? Icons.text_snippet_outlined
                                : Icons.description_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(document.name,
                                    style: theme.textTheme.titleLarge),
                                Text(
                                  'Modified ${document.modifiedAt.toLocal().toString().split('.').first}',
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'This workspace'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _Stat(
                    value: documents.documents.length.toString(),
                    label: 'Documents',
                  ),
                ),
                const VerticalDivider(),
                Expanded(
                  child: _Stat(
                    value: history.items.length.toString(),
                    label: 'Saved results',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Text(value, style: theme.textTheme.displaySmall),
        Text(label, style: theme.textTheme.bodyMedium),
      ],
    );
  }
}
