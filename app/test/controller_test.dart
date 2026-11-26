import 'package:flutter_test/flutter_test.dart';

import 'package:paraphrase_me/core/error/failure.dart';
import 'package:paraphrase_me/features/history/domain/history_item.dart';
import 'package:paraphrase_me/features/history/presentation/state/history_controller.dart';
import 'package:paraphrase_me/features/paraphrasing/data/paraphrasing_repository.dart';
import 'package:paraphrase_me/features/paraphrasing/domain/rewrite_result.dart';
import 'package:paraphrase_me/features/paraphrasing/presentation/state/paraphrasing_controller.dart';

class FakeRepository extends ParaphrasingRepository {
  FakeRepository({this.result, this.failure});

  final RewriteResult? result;
  final Failure? failure;
  String? lastText;
  String? lastMode;
  String? lastStrength;

  @override
  Future<RewriteResult> rewrite({
    required String text,
    required String mode,
    required String strength,
  }) async {
    lastText = text;
    lastMode = mode;
    lastStrength = strength;
    if (failure != null) throw failure!;
    return result!;
  }
}

RewriteResult sampleResult() => RewriteResult(
      text: 'Students use about 20 sources in 2024.',
      mode: 'academic',
      strength: 'moderate',
      usage: const RewriteUsage(
        promptTokens: 3,
        completionTokens: 4,
        totalTokens: 7,
        requests: 1,
      ),
    );

void main() {
  test('paraphrasing controller tracks text and selection', () {
    final controller = ParaphrasingController();
    addTearDown(controller.dispose);

    controller.originalController.text = 'One two three';
    expect(controller.wordCount, 3);
    expect(controller.characterCount, 13);
    expect(controller.canRequestRewrite, isTrue);

    controller.setMode('Formal');
    controller.setStrength('Extensive');
    expect(controller.mode, 'Formal');
    expect(controller.strength, 'Extensive');

    controller.setMode('Unknown');
    expect(controller.mode, 'Formal');

    controller.clear();
    expect(controller.wordCount, 0);
    expect(controller.canRequestRewrite, isFalse);
  });

  test('paraphrasing controller stores a real service result', () async {
    final repository = FakeRepository(result: sampleResult());
    final controller = ParaphrasingController(repository: repository);
    addTearDown(controller.dispose);

    controller.originalController.text = 'Students utilize approximately 20 sources in 2024.';
    controller.setMode('Academic');
    await controller.requestRewrite();

    expect(controller.isLoading, isFalse);
    expect(controller.error, isNull);
    expect(controller.result?.text, sampleResult().text);
    expect(repository.lastMode, 'Academic');
    expect(repository.lastStrength, 'Moderate');
    expect(repository.lastText, contains('20 sources'));
  });

  test('successful rewrite asks history to refresh', () async {
    var refreshes = 0;
    final controller = ParaphrasingController(
      repository: FakeRepository(result: sampleResult()),
      onRewriteSuccess: () => refreshes++,
    );
    addTearDown(controller.dispose);

    controller.originalController.text = 'Rewrite this passage.';
    await controller.requestRewrite();

    expect(refreshes, 1);
  });

  test('paraphrasing controller surfaces service errors safely', () async {
    final repository = FakeRepository(
      failure: const ServerFailure('The writing service is unavailable.', statusCode: 503),
    );
    final controller = ParaphrasingController(repository: repository);
    addTearDown(controller.dispose);

    controller.originalController.text = 'Rewrite this passage.';
    await controller.requestRewrite();

    expect(controller.result, isNull);
    expect(controller.error, 'The writing service is unavailable.');
  });

  test('history controller filters by query and mode', () {
    final controller = HistoryController();
    addTearDown(controller.dispose);

    controller.addItem(
      HistoryItem(
        id: '1',
        originalText: 'Original draft',
        rewrittenText: 'Polished draft',
        mode: 'Formal',
        createdAt: DateTime(2026),
      ),
    );
    controller.addItem(
      HistoryItem(
        id: '2',
        originalText: 'Another passage',
        rewrittenText: 'Another result',
        mode: 'Simple',
        createdAt: DateTime(2026),
      ),
    );

    expect(controller.filteredItems, hasLength(2));
    controller.setQuery('polished');
    expect(controller.filteredItems, hasLength(1));
    controller.setModeFilter('Simple');
    expect(controller.filteredItems, isEmpty);
  });
}
