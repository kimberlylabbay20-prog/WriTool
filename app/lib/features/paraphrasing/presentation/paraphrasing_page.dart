import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../documents/presentation/state/documents_controller.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/info_banner.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import 'state/paraphrasing_controller.dart';

class ParaphrasingPage extends StatefulWidget {
  const ParaphrasingPage({super.key});

  @override
  State<ParaphrasingPage> createState() => _ParaphrasingPageState();
}

class _ParaphrasingPageState extends State<ParaphrasingPage> {
  static const List<String> _narrowViews = <String>['Input', 'Output', 'Compare'];

  late final ParaphrasingController _controller;
  String _narrowView = _narrowViews.first;

  @override
  void initState() {
    super.initState();
    _controller = context.read<ParaphrasingController>();
    _controller.originalController.addListener(_handleTextChanged);
  }

  @override
  void dispose() {
    _controller.originalController.removeListener(_handleTextChanged);
    super.dispose();
  }

  void _handleTextChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ParaphrasingController>();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const PageHeader(
            title: 'Paraphrasing workspace',
            subtitle: 'Rewrite text while preserving meaning and key details.',
          ),
          if (controller.notice != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            InfoBanner(message: controller.notice!, icon: Icons.info_outline),
          ],
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              if (constraints.maxWidth >= 900) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: _inputCard(context, controller)),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: _outputCard(context, controller)),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SegmentedButton<String>(
                    segments: <ButtonSegment<String>>[
                      for (final view in _narrowViews)
                        ButtonSegment<String>(value: view, label: Text(view)),
                    ],
                    selected: <String>{_narrowView},
                    onSelectionChanged: (selection) =>
                        setState(() => _narrowView = selection.first),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (_narrowView != 'Output') _inputCard(context, controller),
                  if (_narrowView == 'Compare') const SizedBox(height: AppSpacing.md),
                  if (_narrowView != 'Input') _outputCard(context, controller),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _inputCard(BuildContext context, ParaphrasingController controller) {
    final theme = Theme.of(context);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(
            title: 'Original text',
            action: TextButton.icon(
              onPressed: controller.canRequestRewrite ? controller.clear : null,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Clear'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('original-text-field'),
            controller: controller.originalController,
            minLines: 6,
            maxLines: 12,
            maxLength: 8000,
            textAlignVertical: TextAlignVertical.top,
            decoration: const InputDecoration(
              hintText: 'Paste or type the text you want to work with.',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              Text(
                '${controller.wordCount} words · ${controller.characterCount} characters',
                style: theme.textTheme.bodyMedium,
              ),
              FilledButton.icon(
                onPressed: controller.canRequestRewrite
                    ? () => controller.requestRewrite()
                    : null,
                icon: controller.isLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.edit_outlined),
                label: Text(controller.isLoading ? 'Rewriting...' : 'Rewrite text'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text('Mode', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final mode in ParaphrasingController.modes)
                ChoiceChip(
                  label: Text(mode),
                  selected: controller.mode == mode,
                  onSelected: (_) => controller.setMode(mode),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Rewriting strength', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<String>(
            segments: <ButtonSegment<String>>[
              for (final strength in ParaphrasingController.strengths)
                ButtonSegment<String>(value: strength, label: Text(strength)),
            ],
            selected: <String>{controller.strength},
            onSelectionChanged: (selection) =>
                controller.setStrength(selection.first),
          ),
        ],
      ),
    );
  }

  Widget _outputCard(BuildContext context, ParaphrasingController controller) {
    final theme = Theme.of(context);
    final result = controller.result;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final actions = Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: result == null
                        ? null
                        : () => _copyResult(context, result.text),
                    icon: const Icon(Icons.copy_outlined),
                    label: const Text('Copy'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('save-result-as-document'),
                    onPressed: result == null
                        ? null
                        : () => _saveAsDocument(context, result.text),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save as document'),
                  ),
                ],
              );
              if (constraints.maxWidth >= 520) {
                return SectionHeader(title: 'Rewritten text', action: actions);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Rewritten text', style: theme.textTheme.titleLarge),
                  const SizedBox(height: AppSpacing.sm),
                  actions,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 220),
            child: _outputState(controller),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            result == null
                ? 'Selected mode: ${controller.mode} · ${controller.strength} strength'
                : 'Selected mode: ${controller.mode} · ${controller.strength} strength · '
                    '${result.usage.totalTokens} tokens used',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  Widget _outputState(ParaphrasingController controller) {
    if (controller.isLoading) {
      return const LoadingStateView(message: 'Rewriting your text...');
    }
    if (controller.error != null) {
      return ErrorStateView(
        message: controller.error!,
        onRetry: controller.canRequestRewrite
            ? () => controller.requestRewrite()
            : null,
      );
    }
    final result = controller.result;
    if (result == null) {
      return const EmptyStateView(
        compact: true,
        icon: Icons.compare_arrows_outlined,
        title: 'No rewritten text yet',
        message: 'Enter text and choose Rewrite text to see the result.',
      );
    }
    return SingleChildScrollView(
      child: SelectableText(
        key: const Key('rewritten-text'),
        result.text,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    );
  }

  Future<void> _saveAsDocument(BuildContext context, String text) async {
    final documents = context.read<DocumentsController>();
    final stamp = DateTime.now()
        .toLocal()
        .toString()
        .replaceAll(RegExp(r'[:.\s]'), '_');
    final saved = await documents.createDocument(
      name: 'Rewrite_$stamp.txt',
      text: text,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Result saved in the Document Center.'
              : documents.error ?? 'The result could not be saved.',
        ),
      ),
    );
  }

  Future<void> _copyResult(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(content: Text('Rewritten text copied.')),
    );
  }
}
