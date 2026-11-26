import 'package:flutter_test/flutter_test.dart' hide ComparisonResult;

import 'package:paraphrase_me/core/error/failure.dart';
import 'package:paraphrase_me/features/writing_tools/data/writing_tools_repository.dart';
import 'package:paraphrase_me/features/writing_tools/domain/tool_result.dart';
import 'package:paraphrase_me/features/writing_tools/presentation/state/writing_tools_controller.dart';

const ToolMetadata _metadata = ToolMetadata(
  provider: 'local_transform',
  usage: ToolUsage(
    promptTokens: 3,
    completionTokens: 4,
    totalTokens: 7,
    requests: 1,
  ),
  warnings: <String>['Review the result carefully.'],
);

class FakeWritingToolsRepository extends WritingToolsRepository {
  FakeWritingToolsRepository({
    this.grammar,
    this.summary,
    this.sentences,
    this.vocabulary,
    this.toneResult,
    this.comparison,
    this.failure,
  }); // a fake repo that returns preset results or throws a preset fsailure for testing the controller.

  GrammarResult? grammar;
  SummaryResult? summary;
  SentenceRewriteResult? sentences;
  VocabularyResult? vocabulary;
  ToneResult? toneResult;
  ComparisonResult? comparison;
  Failure? failure;
  String? lastTone;
  String? lastDepth;
  int calls = 0;

  @override
  Future<GrammarResult> improveGrammar(String text) async {
    calls++;
    if (failure != null) throw failure!;
    return grammar!;
  } // the test verifies that the controller stores grammar results and prepares the revised version correctly.

  @override
  Future<SummaryResult> summarize(String text, String depth) async {
    calls++;
    lastDepth = depth;
    if (failure != null) throw failure!;
    return summary!;
  } // the test verifies that the controller passes tone and summary depth selections correctly.

  @override
  Future<SentenceRewriteResult> rewriteSentences(
    String text,
    String? sentence,
  ) async {
    calls++;
    if (failure != null) throw failure!;
    return sentences!;
  } // the test verifies that sentence alternatives can be used while keeping the passage correctly.

  @override
  Future<VocabularyResult> enhanceVocabulary(String text, String tone) async {
    calls++;
    lastTone = tone;
    if (failure != null) throw failure!;
    return vocabulary!;
  }

  @override
  Future<ToneResult> adjustTone(String text, String tone) async {
    calls++;
    lastTone = tone;
    if (failure != null) throw failure!;
    return toneResult!;
  } // the test verifies that the controller passes tone and summary depth selections correctly.

  @override
  Future<ComparisonResult> compare(String original, String revised) async {
    calls++;
    if (failure != null) throw failure!;
    return comparison!;
  }
}

void main() {
  test(
    'controller stores grammar result and prepares the revised version',
    () async {
      final repository = FakeWritingToolsRepository(
        grammar: GrammarResult(
          text: 'The class agreed.',
          issues: const <GrammarIssue>[
            GrammarIssue(
              original: 'The the',
              suggestion: 'The',
              explanation: 'Removed a repeated word.',
            ),
          ],
          metadata: _metadata,
        ),
      );
      final controller = WritingToolsController(repository: repository);
      addTearDown(controller.dispose);

      controller.originalController.text = 'The the class agreed.';
      await controller.runTool();

      expect(controller.isLoading, isFalse);
      expect(controller.error, isNull);
      expect(controller.grammarResult?.text, 'The class agreed.');
      expect(controller.grammarResult?.issues, hasLength(1));
      expect(controller.revisedController.text, 'The class agreed.');
      expect(controller.notice, contains('Review the result carefully.'));
    },
  ); // the test verifies that the controller stores grammar results and prepares the revised version correctly.

  test(
    'controller passes tone and summary depth selections',
    () async {
      final repository = FakeWritingToolsRepository(
        toneResult: ToneResult(
          text: 'Formal text',
          tone: 'formal',
          metadata: _metadata,
        ),
        summary: SummaryResult(
          short: 'Short.',
          detailed: 'Detailed.',
          mainIdeas: const <String>['Idea.'],
          keyPoints: const <String>['Point.'],
          metadata: _metadata,
        ),
      );
      final controller = WritingToolsController(repository: repository);
      addTearDown(controller.dispose);
      controller.originalController.text = 'Some text about a topic.';

      controller.setTool('Tone');
      controller.setTone('Academic');
      await controller.runTool();
      expect(repository.lastTone, 'Academic');
      expect(controller.toneResult?.text, 'Formal text');

      controller.setTool('Summarize');
      controller.setDepth('Detailed');
      await controller.runTool();
      expect(repository.lastDepth, 'Detailed');
      expect(controller.summaryResult?.short, 'Short.');
    },
  ); // the test verifies that the controller passes tone and summary depth selections correctly.

  test(
    'sentence alternatives can be used while keeping the passage',
    () async {
      const passage = 'He go to school. It is nearby.';
      const selected = 'He go to school.';
      const alternative = 'He goes to school.';
      final repository = FakeWritingToolsRepository(
        sentences: SentenceRewriteResult(
          sentence: selected,
          passage: passage,
          alternatives: const <String>[alternative, 'He attends school.'],
          metadata: _metadata,
        ),
      );
      final controller = WritingToolsController(repository: repository);
      addTearDown(controller.dispose);
      controller.originalController.text = passage;
      controller.setTool('Sentences');

      expect(controller.sentences, hasLength(2));
      controller.selectSentence(selected);
      await controller.runTool();

      expect(controller.sentenceResult?.alternatives, hasLength(2));
      expect(controller.revisedController.text, passage);
      controller.useAlternative(alternative);
      expect(controller.revisedController.text, '$alternative It is nearby.');
    },
  ); // the test verifies that sentence alternatives can be used while keeping the passage correctly.

  test(
    'controller stores comparison results and surfaces errors',
    () async {
      final comparison = ComparisonResult(
        original: '20 sources',
        revised: '30 sources',
        segments: const <ComparisonSegment>[
          ComparisonSegment(type: 'removed', text: '20', meaningful: true),
          ComparisonSegment(type: 'added', text: '30', meaningful: true),
        ],
        added: 1,
        removed: 1,
        hasChanges: true,
      );
      final repository = FakeWritingToolsRepository(comparison: comparison);
      final controller = WritingToolsController(repository: repository);
      addTearDown(controller.dispose);
      controller.originalController.text = '20 sources';
      controller.revisedController.text = '30 sources';

      await controller.runComparison();
      expect(controller.comparison?.hasChanges, isTrue);
      expect(controller.comparison?.segments, hasLength(2));

      repository.failure = const ServerFailure(
        'The writing service is unavailable.',
      );
      await controller.runComparison();
      expect(controller.comparison, isNull);
      expect(controller.comparisonError, 'The writing service is unavailable.');
    },
  ); // the test verifies that the controller stores comparison results and surfaces errors correctly.

  test('empty input is validated before calling the service', () async {
    final repository = FakeWritingToolsRepository();
    final controller = WritingToolsController(repository: repository);
    addTearDown(controller.dispose);

    await controller.runTool();

    expect(repository.calls, 0);
    expect(controller.error, contains('Enter some text'));
    expect(controller.result, isNull);
  });

  test('changing tools clears stale results and errors', () async {
    final repository = FakeWritingToolsRepository(
      grammar: GrammarResult(
        text: 'Clean text.',
        issues: const <GrammarIssue>[],
        metadata: _metadata,
      ),
    );
    final controller = WritingToolsController(repository: repository);
    addTearDown(controller.dispose);
    controller.originalController.text = 'Clean text.';
    await controller.runTool();
    expect(
      controller.grammarResult,
      isNotNull,
    ); // the controller has a grammar result after running the tool.

    controller.setTool('Compare');

    expect(controller.grammarResult, isNull);
    expect(controller.error, isNull);
    expect(controller.notice, isNull);
  });
}
