import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/info_banner.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../domain/tool_result.dart';
import '../domain/writing_tool_info.dart';
import 'state/writing_tools_controller.dart';

class WritingToolsPage extends StatefulWidget {
  const WritingToolsPage({super.key});

  @override
  State<WritingToolsPage> createState() => _WritingToolsPageState();
}

class _WritingToolsPageState extends State<WritingToolsPage> {
  static const List<String> _narrowViews = <String>['Input', 'Result'];

  late final WritingToolsController _controller;
  String _narrowView = _narrowViews.first;

  @override
  void initState() {
    super.initState();
    _controller = context.read<WritingToolsController>();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WritingToolsController>();
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const PageHeader(
            title: 'Writing tools',
            subtitle: 'Improve, summarize, and compare your writing.',
          ),
          if (controller.notice != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            InfoBanner(message: controller.notice!, icon: Icons.info_outline),
          ],
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: 'Choose a tool',
            action: Text('${WritingToolsCatalog.readyCount} available'),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final tool in WritingToolsCatalog.tools)
                ChoiceChip(
                  key: Key('writing-tool-${tool.key}'),
                  avatar: Icon(tool.icon, size: 18),
                  label: Text(tool.label),
                  selected: controller.tool == tool.key,
                  onSelected: tool.isReady ? (_) => controller.setTool(tool.key) : null,
                  tooltip: tool.isReady ? null : 'Not yet available',
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            WritingToolsCatalog.forTool(controller.tool).description,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              if (constraints.maxWidth >= 1000) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: _inputCard(context, controller)),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: _resultCard(context, controller)),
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
                  if (_narrowView == 'Input') _inputCard(context, controller),
                  if (_narrowView == 'Result') _resultCard(context, controller),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _inputCard(BuildContext context, WritingToolsController controller) {
    final theme = Theme.of(context);
    final isComparison = controller.tool == 'Compare';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(
            title: isComparison ? 'Text to compare' : 'Original text',
            action: TextButton.icon(
              onPressed: controller.clear,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Clear'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('writing-tools-original-field'),
            controller: controller.originalController,
            onChanged: (_) => controller.handleInputChanged(),
            minLines: 6,
            maxLines: 12,
            maxLength: WritingToolsController.maxCharacters,
            textAlignVertical: TextAlignVertical.top,
            decoration: InputDecoration(
              hintText: isComparison
                  ? 'Paste the original version here.'
                  : 'Paste or type the text you want to work with.',
              alignLabelWithHint: true,
            ),
          ),
          if (isComparison) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text('Revised text', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const Key('writing-tools-revised-field'),
              controller: controller.revisedController,
              onChanged: (_) => controller.handleInputChanged(),
              minLines: 4,
              maxLines: 8,
              maxLength: WritingToolsController.maxCharacters,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(
                hintText: 'Paste the revised version here.',
                alignLabelWithHint: true,
              ),
            ),
          ],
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
                key: const Key('writing-tools-run'),
                onPressed: isComparison
                    ? (controller.canCompare ? controller.runTool : null)
                    : (controller.canRun ? controller.runTool : null),
                icon: controller.isLoading || controller.isComparing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(WritingToolsCatalog.forTool(controller.tool).icon),
                label: Text(_actionLabel(controller.tool)),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          _options(context, controller),
        ],
      ),
    );
  }

  Widget _options(BuildContext context, WritingToolsController controller) {
    final theme = Theme.of(context);
    final tool = controller.tool;

    if (tool == 'Summarize') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Summary length', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<String>(
            segments: <ButtonSegment<String>>[
              for (final depth in WritingToolsController.depths)
                ButtonSegment<String>(value: depth, label: Text(depth)),
            ],
            selected: <String>{controller.depth},
            onSelectionChanged: (selection) => controller.setDepth(selection.first),
          ),
        ],
      );
    }

    if (tool == 'Vocabulary' || tool == 'Tone') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Writing tone', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final tone in WritingToolsController.tones)
                ChoiceChip(
                  label: Text(tone),
                  selected: controller.tone == tone,
                  onSelected: (_) => controller.setTone(tone),
                ),
            ],
          ),
        ],
      );
    }

    if (tool == 'Sentences') {
      final options = controller.sentences;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Sentence to rewrite', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          if (options.isEmpty)
            const Text('Enter some text to choose a sentence.')
          else
            DropdownButtonFormField<String>(
              key: const Key('writing-tools-sentence-select'),
              initialValue: options.contains(controller.selectedSentence)
                  ? controller.selectedSentence
                  : options.first,
              decoration: const InputDecoration(
                labelText: 'Selected sentence',
                alignLabelWithHint: true,
              ),
              items: <DropdownMenuItem<String>>[
                for (final option in options)
                  DropdownMenuItem<String>(value: option, child: Text(option)),
              ],
              onChanged: (value) {
                if (value != null) controller.selectSentence(value);
              },
            ),
        ],
      );
    }

    if (tool == 'Compare') {
      return const InfoBanner(
        message:
            'Meaningful word changes are highlighted. Copy either version when you are done.',
        icon: Icons.compare_arrows_outlined,
      );
    }

    return const InfoBanner(
      message:
          'Grammar checks keep your original meaning while correcting issues they find.',
      icon: Icons.spellcheck_outlined,
    );
  }

  Widget _resultCard(BuildContext context, WritingToolsController controller) {
    final theme = Theme.of(context);
    final copyAction = _copyAction(context, controller);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(title: _resultTitle(controller.tool), action: copyAction),
          const SizedBox(height: AppSpacing.md),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 340),
            child: _resultState(controller),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _resultFooter(controller),
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  String _resultTitle(String tool) {
    switch (tool) {
      case 'Grammar':
        return 'Grammar review';
      case 'Summarize':
        return 'Summary';
      case 'Sentences':
        return 'Alternative sentences';
      case 'Vocabulary':
        return 'Vocabulary suggestions';
      case 'Tone':
        return 'Adjusted text';
      default:
        return 'Text comparison';
    }
  }

  String _actionLabel(String tool) {
    switch (tool) {
      case 'Grammar':
        return 'Check grammar';
      case 'Summarize':
        return 'Summarize';
      case 'Sentences':
        return 'Rewrite sentence';
      case 'Vocabulary':
        return 'Enhance vocabulary';
      case 'Tone':
        return 'Adjust tone';
      default:
        return 'Compare texts';
    }
  }

  String _loadingMessage(String tool) {
    switch (tool) {
      case 'Grammar':
        return 'Checking your grammar...';
      case 'Summarize':
        return 'Preparing your summary...';
      case 'Sentences':
        return 'Rewriting your sentence...';
      case 'Vocabulary':
        return 'Reviewing your vocabulary...';
      case 'Tone':
        return 'Adjusting the tone...';
      default:
        return 'Comparing your texts...';
    }
  }

  Widget? _copyAction(BuildContext context, WritingToolsController controller) {
    final text = _copyText(controller);
    if (text == null) return null;
    return OutlinedButton.icon(
      key: const Key('writing-tools-copy'),
      onPressed: () => _copy(context, text),
      icon: const Icon(Icons.copy_outlined),
      label: const Text('Copy'),
    );
  }

  String? _copyText(WritingToolsController controller) {
    if (controller.tool == 'Compare') return null;
    final grammar = controller.grammarResult;
    if (grammar != null) return grammar.text;
    final summary = controller.summaryResult;
    if (summary != null) {
      return <String>[
        'Short summary',
        summary.short,
        '',
        'Detailed summary',
        summary.detailed,
        '',
        'Main ideas',
        ...summary.mainIdeas.map((item) => '• $item'),
        '',
        'Key points',
        ...summary.keyPoints.map((item) => '• $item'),
      ].join('\n');
    }
    final vocabulary = controller.vocabularyResult;
    if (vocabulary != null) return vocabulary.text;
    final tone = controller.toneResult;
    if (tone != null) return tone.text;
    return null;
  }

  String _resultFooter(WritingToolsController controller) {
    final metadata = switch (controller.result) {
      GrammarResult(:final metadata) => metadata,
      SummaryResult(:final metadata) => metadata,
      SentenceRewriteResult(:final metadata) => metadata,
      VocabularyResult(:final metadata) => metadata,
      ToneResult(:final metadata) => metadata,
      _ => null,
    };
    if (metadata == null) {
      return 'Choose a tool and run it to see the result.';
    }
    return '${metadata.provider} · ${metadata.usage.totalTokens} tokens used';
  }

  Widget _resultState(WritingToolsController controller) {
    if (controller.tool == 'Compare') return _comparisonState(controller);

    if (controller.isLoading) {
      return LoadingStateView(message: _loadingMessage(controller.tool));
    }
    if (controller.error != null) {
      return ErrorStateView(
        message: controller.error!,
        onRetry: controller.canRun ? controller.runTool : null,
      );
    }

    switch (controller.tool) {
      case 'Grammar':
        final result = controller.grammarResult;
        if (result == null) {
          return const EmptyStateView(
            compact: true,
            icon: Icons.spellcheck_outlined,
            title: 'No review yet',
            message: 'Enter text and choose Check grammar to see the result.',
          );
        }
        return _grammarView(context, result);
      case 'Summarize':
        final result = controller.summaryResult;
        if (result == null) {
          return const EmptyStateView(
            compact: true,
            icon: Icons.summarize_outlined,
            title: 'No summary yet',
            message: 'Enter text and choose Summarize to see the result.',
          );
        }
        return _summaryView(result);
      case 'Sentences':
        final result = controller.sentenceResult;
        if (result == null) {
          return const EmptyStateView(
            compact: true,
            icon: Icons.edit_note_outlined,
            title: 'No alternatives yet',
            message: 'Choose a sentence and rewrite it to see alternatives.',
          );
        }
        return _sentenceView(context, result);
      case 'Vocabulary':
        final result = controller.vocabularyResult;
        if (result == null) {
          return const EmptyStateView(
            compact: true,
            icon: Icons.auto_stories_outlined,
            title: 'No suggestions yet',
            message: 'Enter text and enhance the vocabulary to see suggestions.',
          );
        }
        return _vocabularyView(context, result);
      case 'Tone':
        final result = controller.toneResult;
        if (result == null) {
          return const EmptyStateView(
            compact: true,
            icon: Icons.tune,
            title: 'No adjusted text yet',
            message: 'Enter text and choose a tone to see the result.',
          );
        }
        return _toneView(context, result);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _grammarView(BuildContext context, GrammarResult result) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Corrected text', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        SelectableText(
          key: const Key('grammar-corrected-text'),
          result.text,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.lg),
        const Divider(),
        const SizedBox(height: AppSpacing.md),
        Text(
          result.issues.isEmpty ? 'No grammar issues found' : 'Notes',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (result.issues.isEmpty)
          const Text('This passage reads clearly as written.')
        else
          Column(
            children: <Widget>[
              for (final issue in result.issues)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        RichText(
                          text: TextSpan(
                            style: theme.textTheme.bodyLarge,
                            children: <TextSpan>[
                              TextSpan(
                                text: issue.original,
                                style: const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              const TextSpan(text: '  →  '),
                              TextSpan(
                                text: issue.suggestion,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(issue.explanation, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _summaryView(SummaryResult result) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _copyableSection(
          context,
          title: 'Short summary',
          text: result.short,
          textKey: const Key('summary-short'),
        ),
        const SizedBox(height: AppSpacing.md),
        _copyableSection(
          context,
          title: 'Detailed summary',
          text: result.detailed,
          textKey: const Key('summary-detailed'),
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Main ideas', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        ...result.mainIdeas.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text('• $item', style: theme.textTheme.bodyLarge),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Key points', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        ...result.keyPoints.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text('• $item', style: theme.textTheme.bodyLarge),
          ),
        ),
      ],
    );
  }

  Widget _copyableSection(
    BuildContext context, {
    required String title,
    required String text,
    required Key textKey,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeader(
          title: title,
          action: TextButton.icon(
            onPressed: () => _copy(context, text),
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copy'),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(text, key: textKey, style: theme.textTheme.bodyLarge),
      ],
    );
  }

  Widget _sentenceView(BuildContext context, SentenceRewriteResult result) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Selected sentence', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        SelectableText(
          key: const Key('sentence-selected'),
          result.sentence,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        const Divider(),
        const SizedBox(height: AppSpacing.md),
        Text('Alternatives', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        for (var index = 0; index < result.alternatives.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SelectableText(
                    key: Key('sentence-alternative-$index'),
                    result.alternatives[index],
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => _copy(context, result.alternatives[index]),
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('Copy'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      TextButton.icon(
                        key: Key('sentence-use-$index'),
                        onPressed: () =>
                            _controller.useAlternative(result.alternatives[index]),
                        icon: const Icon(Icons.compare_arrows_outlined),
                        label: const Text('Use in comparison'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _vocabularyView(BuildContext context, VocabularyResult result) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Revised text', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        SelectableText(
          key: const Key('vocabulary-text'),
          result.text,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.lg),
        const Divider(),
        const SizedBox(height: AppSpacing.md),
        Text(
          result.suggestions.isEmpty ? 'No changes suggested' : 'Suggestions',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final suggestion in result.suggestions)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: RichText(
              text: TextSpan(
                style: theme.textTheme.bodyLarge,
                children: <TextSpan>[
                  TextSpan(text: suggestion.original),
                  const TextSpan(text: '  →  '),
                  TextSpan(
                    text: suggestion.suggestion,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        if (result.suggestions.isNotEmpty)
          Text(
            result.suggestions.map((item) => item.reason).toSet().join(' '),
            style: theme.textTheme.bodyMedium,
          ),
      ],
    );
  }

  Widget _toneView(BuildContext context, ToneResult result) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Tone: ${result.tone}', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        SelectableText(
          key: const Key('tone-text'),
          result.text,
          style: theme.textTheme.bodyLarge,
        ),
      ],
    );
  }

  Widget _comparisonState(WritingToolsController controller) {
    if (controller.isComparing) {
      return const LoadingStateView(message: 'Comparing your texts...');
    }
    if (controller.comparisonError != null) {
      return ErrorStateView(
        message: controller.comparisonError!,
        onRetry: controller.canCompare ? controller.runComparison : null,
      );
    }
    final comparison = controller.comparison;
    if (comparison == null) {
      return const EmptyStateView(
        compact: true,
        icon: Icons.compare_arrows_outlined,
        title: 'No comparison yet',
        message: 'Add both versions and choose Compare texts to see the changes.',
      );
    }
    return _comparisonView(context, comparison);
  }

  Widget _comparisonView(BuildContext context, ComparisonResult comparison) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spans = <TextSpan>[
      for (final segment in comparison.segments)
        TextSpan(
          text: segment.text,
          style: TextStyle(
            backgroundColor: segment.meaningful
                ? (segment.type == 'added'
                    ? scheme.primaryContainer
                    : scheme.errorContainer)
                : Colors.transparent,
            color: segment.meaningful
                ? (segment.type == 'added'
                    ? scheme.onPrimaryContainer
                    : scheme.onErrorContainer)
                : null,
            decoration: segment.meaningful && segment.type == 'removed'
                ? TextDecoration.lineThrough
                : TextDecoration.none,
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          comparison.hasChanges
              ? '${comparison.added} words added · ${comparison.removed} words removed'
              : 'No meaningful changes',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.md),
        SectionHeader(
          title: 'Original',
          action: TextButton.icon(
            key: const Key('comparison-copy-original'),
            onPressed: () => _copy(context, comparison.original),
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copy'),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(
          key: const Key('comparison-original'),
          comparison.original,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.md),
        SectionHeader(
          title: 'Revised',
          action: TextButton.icon(
            key: const Key('comparison-copy-revised'),
            onPressed: () => _copy(context, comparison.revised),
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copy'),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(
          key: const Key('comparison-revised'),
          comparison.revised,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.lg),
        const Divider(),
        const SizedBox(height: AppSpacing.md),
        Text('Highlighted changes', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        SelectableText.rich(
          key: const Key('comparison-highlights'),
          TextSpan(style: theme.textTheme.bodyLarge, children: spans),
        ),
      ],
    );
  }

  Future<void> _copy(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(content: Text('Copied to clipboard.')),
    );
  }
}
