import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paraphrase_me/core/constants/app_constants.dart';
import 'package:paraphrase_me/core/constants/app_modules.dart';
import 'package:paraphrase_me/features/paraphrasing/data/paraphrasing_repository.dart';
import 'package:paraphrase_me/features/paraphrasing/domain/rewrite_result.dart';

import 'helpers.dart';

class FakeRewriteRepository extends ParaphrasingRepository {
  @override
  Future<RewriteResult> rewrite({
    required String text,
    required String mode,
    required String strength,
  }) async {
    return RewriteResult(
      text: 'Students use about 20 sources in 2024.',
      mode: mode.toLowerCase(),
      strength: strength.toLowerCase(),
      usage: const RewriteUsage(
        promptTokens: 3,
        completionTokens: 4,
        totalTokens: 7,
        requests: 1,
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> goTo(WidgetTester tester, AppModule module) async {
    final isRail = find.byType(NavigationRail).evaluate().isNotEmpty;
    final finder = isRail ? find.byType(NavigationRail) : find.byType(NavigationBar);
    final label = isRail ? module.label : module.compactLabel;
    await tester.tap(
      find.descendant(of: finder, matching: find.text(label)),
    );
    await tester.pumpAndSettle();
  }

  int selectedIndex(WidgetTester tester) {
    if (find.byType(NavigationRail).evaluate().isNotEmpty) {
      return tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex ?? -1;
    }
    return tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
  }

  testWidgets('desktop layout shows rail and every module is reachable',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(authenticatedApp());
    await tester.pumpAndSettle();

    expect(find.text(AppConstants.appName), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    for (final module in AppModule.values) {
      await goTo(tester, module);
      expect(selectedIndex(tester), module.index);
    }

    expect(
      find.textContaining('privacy preferences sync with your account'),
      findsOneWidget,
    );
  });

  testWidgets('mobile layout shows bottom navigation', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.physicalSize = const Size(2400, 1800);
      tester.view.devicePixelRatio = 3;
    });

    await tester.pumpWidget(authenticatedApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    await goTo(tester, AppModule.paraphrasing);
    expect(selectedIndex(tester), AppModule.paraphrasing.index);
    expect(find.byKey(const Key('original-text-field')), findsOneWidget);
  });

  testWidgets('compact navigation labels stay short and reachable on narrow phones',
      (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.physicalSize = const Size(2400, 1800);
      tester.view.devicePixelRatio = 3;
    });
    for (final width in <double>[320, 360]) {
      tester.view.physicalSize = Size(width, 720);
      await tester.pumpWidget(authenticatedApp());
      await tester.pumpAndSettle();

      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.labelBehavior, NavigationDestinationLabelBehavior.alwaysShow);
      for (final widget in bar.destinations) {
        final destination = widget as NavigationDestination;
        expect(destination.label.contains(' '), isFalse,
            reason: '${destination.label} should stay on one line');
      }
      for (final module in AppModule.values) {
        await goTo(tester, module);
        expect(selectedIndex(tester), module.index);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('dashboard keeps a focused overview without tool cards',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(authenticatedApp());
    await tester.pumpAndSettle();

    expect(find.text('Available writing tools'), findsNothing);
    for (final label in <String>[
      'Grammar improvement',
      'Summarization',
      'Sentence rewriting',
      'Vocabulary enhancement',
      'Tone adjustment',
      'Text comparison',
    ]) {
      expect(find.text(label), findsNothing);
    }
    expect(find.text('Recent documents'), findsOneWidget);
    expect(find.text('This workspace'), findsOneWidget);
  });

  testWidgets('appearance control changes the theme mode',
      (WidgetTester tester) async {
    await tester.pumpWidget(authenticatedApp());
    await tester.pumpAndSettle();

    final initial = tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;
    await tester.tap(find.byTooltip('Change appearance'));
    await tester.pumpAndSettle();
    final changed = tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;

    expect(changed, isNot(initial));
  });

  testWidgets('paraphrasing workspace counts words and clears text',
      (WidgetTester tester) async {
    await tester.pumpWidget(authenticatedApp());
    await tester.pumpAndSettle();
    await goTo(tester, AppModule.paraphrasing);

    await tester.enterText(
      find.byKey(const Key('original-text-field')),
      'Write clear sentences every day',
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('5 words'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(find.textContaining('0 words'), findsOneWidget);
  });

  testWidgets('rewrite request shows the returned text and token usage',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      authenticatedApp(paraphrasing: FakeRewriteRepository()),
    );
    await tester.pumpAndSettle();
    await goTo(tester, AppModule.paraphrasing);

    await tester.enterText(
      find.byKey(const Key('original-text-field')),
      'Students utilize approximately 20 sources in 2024.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rewrite text'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rewritten-text')), findsOneWidget);
    expect(find.text('Students use about 20 sources in 2024.'), findsOneWidget);
    expect(find.textContaining('7 tokens used'), findsOneWidget);
  });

  testWidgets('history search is available with an honest empty state',
      (WidgetTester tester) async {
    await tester.pumpWidget(authenticatedApp());
    await tester.pumpAndSettle();
    await goTo(tester, AppModule.history);

    expect(find.byKey(const Key('history-search-field')), findsOneWidget);
    expect(find.text('No saved results yet'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('history-search-field')), 'draft');
    await tester.pumpAndSettle();

    final field = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('history-search-field')),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.controller.text, 'draft');
    expect(find.text('No saved results yet'), findsOneWidget);
  });
}
