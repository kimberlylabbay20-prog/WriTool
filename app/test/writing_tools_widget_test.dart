import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide ComparisonResult;

import 'package:paraphrase_me/core/constants/app_modules.dart';
import 'package:paraphrase_me/features/writing_tools/data/writing_tools_repository.dart';
import 'package:paraphrase_me/features/writing_tools/domain/tool_result.dart';
import 'package:paraphrase_me/features/writing_tools/domain/writing_tool_info.dart';

import 'helpers.dart';

const ToolMetadata _metadata = ToolMetadata(
  provider: 'local_transform',
  usage: ToolUsage(
    promptTokens: 3,
    completionTokens: 4,
    totalTokens: 7,
    requests: 1,
  ),
);

class FakeWritingToolsRepository extends WritingToolsRepository {
  @override
  Future<GrammarResult> improveGrammar(String text) async => GrammarResult(
        text: 'The class agreed.',
        issues: const <GrammarIssue>[
          GrammarIssue(original: 'The the', suggestion: 'The', explanation: 'Removed a repeated word.'),
        ],
        metadata: _metadata,
      );

  @override
  Future<SummaryResult> summarize(String text, String depth) async => SummaryResult(
        short: 'Students used 20 sources.',
        detailed: 'Students used 20 sources and wrote a report.',
        mainIdeas: const <String>['Sources informed the report.'],
        keyPoints: const <String>['The report used 20 sources.'],
        metadata: _metadata,
      );

  @override
  Future<SentenceRewriteResult> rewriteSentences(
    String text,
    String? sentence,
  ) async =>
      SentenceRewriteResult(
        sentence: sentence ?? 'He go to school.',
        passage: 'He go to school. It is nearby.',
        alternatives: const <String>[
          'He goes to school.',
          'He attends school.',
        ],
        metadata: _metadata,
      );

  @override
  Future<VocabularyResult> enhanceVocabulary(
    String text,
    String tone,
  ) async =>
      VocabularyResult(
        text: 'Students use clear sources.',
        suggestions: const <VocabularySuggestion>[
          VocabularySuggestion(original: 'utilize', suggestion: 'use', reason: 'Plainer wording.'),
        ],
        metadata: _metadata,
      );

  @override
  Future<ToneResult> adjustTone(String text, String tone) async => ToneResult(
        text: 'In everyday terms, this is clear.',
        tone: 'conversational',
        metadata: _metadata,
      );

  @override
  Future<ComparisonResult> compare(
    String original,
    String revised,
  ) async =>
      ComparisonResult(
        original: original,
        revised: revised,
        segments: const <ComparisonSegment>[
          ComparisonSegment(type: 'same', text: 'Students use ', meaningful: false),
          ComparisonSegment(type: 'removed', text: '20', meaningful: true),
          ComparisonSegment(type: 'added', text: '30', meaningful: true),
          ComparisonSegment(type: 'same', text: ' sources.', meaningful: false),
        ],
        added: 1,
        removed: 1,
        hasChanges: true,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> openTools(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    await tester.pumpWidget(
      authenticatedApp(writingTools: FakeWritingToolsRepository()),
    );
    await tester.pumpAndSettle();

    final navigation = find.byType(NavigationRail);
    await tester.tap(
      find.descendant(
        of: navigation,
        matching: find.text(AppModule.writingTools.label),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> chooseTool(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key('writing-tool-$key')));
    await tester.pumpAndSettle();
  }

  testWidgets('grammar tool shows corrected text and grammar notes',
      (WidgetTester tester) async {
    await openTools(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.enterText(
      find.byKey(const Key('writing-tools-original-field')),
      'The the class agreed.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('writing-tools-run')));
    await tester.pumpAndSettle();

    expect(find.text('Grammar review'), findsOneWidget);
    expect(
      find.byKey(const Key('grammar-corrected-text')),
      findsOneWidget,
    );
    expect(find.text('The class agreed.'), findsWidgets);
    expect(find.text('Removed a repeated word.'), findsOneWidget);
    expect(find.byKey(const Key('writing-tools-copy')), findsOneWidget);
  });

  testWidgets('summarization shows every summary section',
      (WidgetTester tester) async {
    await openTools(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await chooseTool(tester, 'Summarize');

    await tester.enterText(
      find.byKey(const Key('writing-tools-original-field')),
      'Students used 20 sources and wrote a report.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('writing-tools-run')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('summary-short')), findsOneWidget);
    expect(find.byKey(const Key('summary-detailed')), findsOneWidget);
    expect(find.text('Main ideas'), findsOneWidget);
    expect(find.text('Key points'), findsOneWidget);
  });

  testWidgets('sentence rewriting offers alternatives usable in comparison',
      (WidgetTester tester) async {
    await openTools(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await chooseTool(tester, 'Sentences');

    await tester.enterText(
      find.byKey(const Key('writing-tools-original-field')),
      'He go to school. It is nearby.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('writing-tools-run')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sentence-alternative-0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('sentence-use-0')));
    await tester.pumpAndSettle();

    await chooseTool(tester, 'Compare');
    expect(
      tester.widget<TextField>(find.byKey(const Key('writing-tools-revised-field')))
          .controller!
          .text,
      'He goes to school. It is nearby.',
    );
  });

  testWidgets('vocabulary tool shows suggestions', (WidgetTester tester) async {
    await openTools(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await chooseTool(tester, 'Vocabulary');

    await tester.enterText(
      find.byKey(const Key('writing-tools-original-field')),
      'Students utilize clear sources.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('writing-tools-run')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('vocabulary-text')), findsOneWidget);
    expect(find.textContaining('utilize'), findsWidgets);
    expect(find.text('Plainer wording.'), findsOneWidget);
  });

  testWidgets('tone tool respects the selected tone', (WidgetTester tester) async {
    await openTools(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await chooseTool(tester, 'Tone');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Conversational'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('writing-tools-original-field')),
      'This is clear.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('writing-tools-run')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tone-text')), findsOneWidget);
    expect(find.text('Tone: conversational'), findsOneWidget);
  });

  testWidgets('writing tools screen lists every tool with its icon and label',
      (WidgetTester tester) async {
    await openTools(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final tool in WritingToolsCatalog.tools) {
      expect(find.byKey(Key('writing-tool-${tool.key}')), findsOneWidget);
      expect(find.text(tool.label), findsOneWidget);
      expect(find.widgetWithIcon(ChoiceChip, tool.icon), findsOneWidget);
    }
  });

  testWidgets('comparison tool highlights changes and copies both versions',
      (WidgetTester tester) async {
    await openTools(tester);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await chooseTool(tester, 'Compare');

    await tester.enterText(
      find.byKey(const Key('writing-tools-original-field')),
      'Students use 20 sources.',
    );
    await tester.enterText(
      find.byKey(const Key('writing-tools-revised-field')),
      'Students use 30 sources.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('writing-tools-run')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('comparison-original')), findsOneWidget);
    expect(find.byKey(const Key('comparison-revised')), findsOneWidget);
    expect(find.byKey(const Key('comparison-highlights')), findsOneWidget);
    expect(find.text('1 words added · 1 words removed'), findsOneWidget);
    expect(
      find.byKey(const Key('comparison-copy-original')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('comparison-copy-revised')),
      findsOneWidget,
    );
  });
}

