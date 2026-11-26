import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:paraphrase_me/core/constants/app_modules.dart';
import 'package:paraphrase_me/features/documents/domain/document_item.dart';
import 'package:paraphrase_me/features/documents/presentation/documents_page.dart';
import 'package:paraphrase_me/features/documents/presentation/state/documents_controller.dart';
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
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text(module.label),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('document center shows, searches, renames, and deletes documents',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final storage = InMemoryDocumentsStorage();

    await tester.pumpWidget(authenticatedApp(documentsStorage: storage));
    await tester.pumpAndSettle();
    await goTo(tester, AppModule.documents);

    expect(find.text('No documents yet'), findsOneWidget);
    final controller = Provider.of<DocumentsController>(
      tester.element(find.byType(DocumentsPage)),
      listen: false,
    );
    await controller.createDocument(
      name: 'Essay.txt',
      text: 'A saved paragraph.',
      format: DocumentFormat.txt,
    );
    await tester.pumpAndSettle();

    expect(storage.documents, hasLength(1));
    expect(find.text('Essay.txt'), findsWidgets);
    expect(find.textContaining('Created here'), findsWidgets);
    expect(find.byKey(const Key('documents-search-field')), findsOneWidget);
    expect(find.byKey(const Key('documents-sort-field')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('documents-search-field')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No matching documents'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Essay.txt'), findsWidgets);

    expect(
      await controller.renameDocument(storage.documents.single.id, 'Final essay.txt'),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(storage.documents.single.name, 'Final essay.txt');
    expect(find.text('Final essay.txt'), findsWidgets);

    expect(await controller.removeDocument(storage.documents.single.id), isTrue);
    await tester.pumpAndSettle();
    expect(storage.documents, isEmpty);
    expect(find.text('No documents yet'), findsOneWidget);
  });

  testWidgets('rewritten text can be saved as a document',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final storage = InMemoryDocumentsStorage();

    await tester.pumpWidget(authenticatedApp(
      documentsStorage: storage,
      paraphrasing: FakeRewriteRepository(),
    ));
    await tester.pumpAndSettle();
    await goTo(tester, AppModule.paraphrasing);

    await tester.enterText(
      find.byKey(const Key('original-text-field')),
      'Students utilize approximately 20 sources in 2024.',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rewrite text'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-result-as-document')));
    await tester.pumpAndSettle();

    expect(storage.documents, hasLength(1));
    expect(storage.documents.single.source, DocumentSource.created);
    expect(
      storage.documents.single.previewText,
      'Students use about 20 sources in 2024.',
    );
  });
}
