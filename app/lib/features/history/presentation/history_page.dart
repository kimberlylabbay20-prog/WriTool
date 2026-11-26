import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_modules.dart';
import '../../../core/navigation/app_navigation_controller.dart';
import '../../../core/theme/app_spacing.dart';
import '../../paraphrasing/presentation/state/paraphrasing_controller.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../domain/history_item.dart';
import 'state/history_controller.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = context.read<HistoryController>();
      if (controller.isAuthenticated) controller.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<HistoryController>();
    final theme = Theme.of(context);
    final results = controller.filteredItems;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: PageHeader(
                  title: 'History',
                  subtitle: 'Results stay in your account until you delete them or delete your account; '
                      'imported document files are never stored.',
                ),
              ),
              OutlinedButton.icon(
                onPressed: controller.items.isEmpty || controller.isLoading
                    ? null
                    : () => _confirmClear(context, controller),
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('Clear all'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            key: const Key('history-search-field'),
            onChanged: controller.setQuery,
            decoration: const InputDecoration(
              hintText: 'Search your results',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final mode in <String>[
                'All modes',
                ...ParaphrasingController.modes,
              ])
                ChoiceChip(
                  label: Text(mode),
                  selected: controller.modeFilter == mode,
                  onSelected: (_) => controller.setModeFilter(mode),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final saved in <bool?>[null, true, false])
                FilterChip(
                  key: Key('history-saved-filter-${saved ?? 'all'}'),
                  label: Text(switch (saved) {
                    null => 'All results',
                    true => 'Saved only',
                    false => 'Not saved',
                  }),
                  selected: controller.savedFilter == saved,
                  onSelected: (_) => controller.setSavedFilter(saved),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (controller.isLoading)
            const LoadingStateView(message: 'Loading your results...')
          else if (controller.error != null)
            ErrorStateView(
              message: controller.error!,
              onRetry: controller.refresh,
            )
          else if (results.isEmpty)
            AppCard(
              child: EmptyStateView(
                icon: Icons.history_outlined,
                title: controller.items.isEmpty
                    ? 'No saved results yet'
                    : 'No matching results',
                message: controller.items.isEmpty
                    ? 'Rewritten text will appear here once you save a result.'
                    : 'Try a different search term, mode, or saved filter.',
              ),
            )
          else
            Column(
              children: <Widget>[
                for (final item in results)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Text(
                                _label(item.mode),
                                style: theme.textTheme.titleLarge,
                              ),
                              const Spacer(),
                              Text(
                                item.createdAt.toLocal().toString().split('.').first,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            item.rewrittenText,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: <Widget>[
                              IconButton(
                                key: Key('history-saved-${item.id}'),
                                tooltip: item.isSaved
                                    ? 'Remove from saved'
                                    : 'Save result',
                                icon: Icon(
                                  item.isSaved
                                      ? Icons.bookmark
                                      : Icons.bookmark_border_outlined,
                                ),
                                onPressed: () => controller.toggleSaved(item),
                              ),
                              IconButton(
                                key: Key('history-delete-${item.id}'),
                                tooltip: 'Delete result',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => controller.deleteItem(item.id),
                              ),
                              const Spacer(),
                              FilledButton.icon(
                                onPressed: () => _reuse(context, item),
                                icon: const Icon(Icons.open_in_new_outlined),
                                label: const Text('Open in workspace'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  String _label(String value) => value.isEmpty
      ? value
      : '${value[0].toUpperCase()}${value.substring(1)}';

  void _reuse(BuildContext context, HistoryItem item) {
    context.read<ParaphrasingController>().openText(
          item.originalText,
          mode: _label(item.mode),
        );
    context.read<AppNavigationController>().goTo(AppModule.paraphrasing);
  }

  Future<void> _confirmClear(
    BuildContext context,
    HistoryController controller,
  ) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Clear all results?'),
        content: const Text(
          'This deletes every result in your account. This cannot be undone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
    if (approved == true) await controller.clearAll();
  }
}
