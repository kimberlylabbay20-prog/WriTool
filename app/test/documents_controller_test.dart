import 'package:flutter_test/flutter_test.dart';

import 'package:paraphrase_me/features/auth/presentation/state/auth_controller.dart';
import 'package:paraphrase_me/features/documents/data/documents_repository.dart';
import 'package:paraphrase_me/features/documents/domain/document_block.dart';
import 'package:paraphrase_me/features/documents/domain/document_item.dart';
import 'package:paraphrase_me/features/documents/domain/document_payload.dart';
import 'package:paraphrase_me/features/documents/presentation/state/documents_controller.dart';

import 'helpers.dart';

class FakeDocumentsRepository extends DocumentsRepository {
  FakeDocumentsRepository({
    this.importPayload = const DocumentPayload(
      filename: 'notes.txt',
      format: 'txt',
      blocks: <DocumentBlock>[DocumentBlock(text: 'Imported text')],
    ),
    this.processPayload = const DocumentPayload(
      filename: 'notes.txt',
      format: 'txt',
      blocks: <DocumentBlock>[DocumentBlock(text: 'Revised text')],
    ),
  }) : super(client: null);

  final DocumentPayload importPayload;
  final DocumentPayload processPayload;
  int importCalls = 0;
  int processCalls = 0;

  @override
  Future<DocumentPayload> importFile({
    required String path,
    required String filename,
  }) async {
    importCalls++;
    return importPayload;
  }

  @override
  Future<DocumentPayload> processFile({
    required String path,
    required String filename,
    required String mode,
    required String strength,
  }) async {
    processCalls++;
    return processPayload;
  }
}

void main() {
  test('created documents persist and can be renamed, searched, and removed',
      () async {
    final storage = InMemoryDocumentsStorage();
    final controller = DocumentsController(storage: storage);
    addTearDown(controller.dispose);
    await controller.load();

    expect(await controller.createDocument(name: 'Notes.txt', text: 'Hello world'), isTrue);
    expect(storage.documents, hasLength(1));
    final id = controller.documents.single.id;

    controller.setQuery('note');
    expect(controller.visibleDocuments, hasLength(1));
    controller.setQuery('missing');
    expect(controller.visibleDocuments, isEmpty);
    controller.clearQuery();
    expect(controller.visibleDocuments, hasLength(1));

    expect(await controller.renameDocument(id, 'Draft.txt'), isTrue);
    expect(storage.documents.single.name, 'Draft.txt');

    final restored = DocumentsController(storage: storage);
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.documents.single.name, 'Draft.txt');
    expect(restored.documents.single.previewText, 'Hello world');

    expect(await restored.removeDocument(id), isTrue);
    expect(storage.documents, isEmpty);
    expect(restored.documents, isEmpty);
  });

  test('processing saves a revised copy and keeps the original', () async {
    final now = DateTime(2026, 1, 2);
    final storage = InMemoryDocumentsStorage();
    storage.documents = <DocumentItem>[
      DocumentItem(
        id: 'imported-1',
        name: 'draft.txt',
        path: 'C:/documents/draft.txt',
        format: DocumentFormat.txt,
        sizeBytes: 100,
        importedAt: now,
        blocks: const <DocumentBlock>[DocumentBlock(text: 'Original text')],
        source: DocumentSource.imported,
      ),
    ];
    final repository = FakeDocumentsRepository();
    final controller = DocumentsController(repository: repository, storage: storage);
    addTearDown(controller.dispose);
    await controller.load();

    final saved = await controller.processSelected(
      mode: 'Standard',
      strength: 'Moderate',
    );

    expect(saved, isTrue);
    expect(repository.processCalls, 1);
    expect(controller.documents, hasLength(2));
    final original = controller.documents.firstWhere(
      (document) => document.source == DocumentSource.imported,
    );
    expect(original.previewText, 'Original text');
    final revised = controller.documents.firstWhere(
      (document) => document.source == DocumentSource.revised,
    );
    expect(revised.name, 'draft (revised).txt');
    expect(revised.previewText, 'Revised text');
    expect(storage.documents, hasLength(2));
  });

  test('guest documents stay separate from account documents', () async {
    final storage = InMemoryDocumentsStorage();
    final accountController = DocumentsController(
      storage: storage,
      auth: FakeAuthController(),
    );
    addTearDown(accountController.dispose);
    await accountController.load();

    expect(
      await accountController.createDocument(
        name: 'account.txt',
        text: 'Account document',
      ),
      isTrue,
    );

    final guestController = DocumentsController(
      storage: storage,
      auth: FakeAuthController(
        initialStatus: AuthStatus.guest,
        guestId: 'guest-a',
      ),
    );
    addTearDown(guestController.dispose);
    await guestController.load();

    expect(guestController.documents, isEmpty);
    expect(
      await guestController.createDocument(
        name: 'guest.txt',
        text: 'Guest document',
      ),
      isTrue,
    );
    expect(guestController.documents.single.name, 'guest.txt');
    expect(storage.documents.single.name, 'account.txt');

    await guestController.load();
    expect(guestController.documents.single.name, 'guest.txt');
  });

  test('importing the same file twice does not duplicate the record', () async {
    final repository = FakeDocumentsRepository();
    final controller = DocumentsController(
      repository: repository,
      storage: InMemoryDocumentsStorage(),
    );
    addTearDown(controller.dispose);
    await controller.load();

    expect(
      await controller.addImportedDocument(
        path: 'C:/documents/notes.txt',
        filename: 'notes.txt',
        sizeBytes: 32,
      ),
      isTrue,
    );
    expect(
      await controller.addImportedDocument(
        path: 'C:/documents/notes.txt',
        filename: 'notes.txt',
        sizeBytes: 32,
      ),
      isTrue,
    );

    expect(repository.importCalls, 1);
    expect(controller.documents, hasLength(1));
    expect(controller.notice, contains('already'));
  });
}
