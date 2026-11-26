import 'package:flutter_test/flutter_test.dart';

import 'package:paraphrase_me/features/auth/presentation/state/auth_controller.dart';
import 'package:paraphrase_me/features/history/data/history_repository.dart';
import 'package:paraphrase_me/features/history/domain/history_item.dart';
import 'package:paraphrase_me/features/history/presentation/state/history_controller.dart';

import 'helpers.dart';

class RecordingHistoryRepository extends HistoryRepository {
  RecordingHistoryRepository(
    this._items,
  ); // fake repo records the last parameters used for loading history

  final List<HistoryItem> _items;
  String? lastQuery;
  String? lastMode;
  bool? lastSaved;
  final List<String> deleted = <String>[];
  int clearCalls = 0;

  @override
  Future<HistoryResult> load({
    String query = '',
    String? mode,
    bool? saved,
    int limit = HistoryRepository.defaultLimit,
    int offset = 0,
  }) async {
    lastQuery = query;
    lastMode = mode;
    lastSaved = saved;
    return HistoryResult(
      items: _items,
      total: _items.length,
      limit: limit,
      offset: offset,
    ); // test verifies that the controller can load filtered history from the repository when authenticated and return the correct items and state.
  }

  @override
  Future<void> delete(String id) async => deleted.add(id);

  @override
  Future<void> clearAll() async => clearCalls++;

  @override
  Future<HistoryItem> setSaved(String id, bool isSaved) async {
    final item = _items.firstWhere((entry) => entry.id == id);
    return item.copyWith(isSaved: isSaved);
  }
}

class InMemoryHistoryLocalStorage implements HistoryLocalStorage {
  final Map<String, List<HistoryItem>> items = <String, List<HistoryItem>>{};

  @override
  Future<List<HistoryItem>> load(String scope) async =>
      List<HistoryItem>.unmodifiable(items[scope] ?? const <HistoryItem>[]);

  @override
  Future<void> save(String scope, List<HistoryItem> entries) async {
    items[scope] = List<HistoryItem>.unmodifiable(entries);
  }
}

HistoryItem item(String id, {bool isSaved = false}) => HistoryItem(
  id: id,
  originalText: 'Original $id',
  rewrittenText: 'Result $id',
  mode: 'academic',
  createdAt: DateTime(2026),
  isSaved: isSaved,
);

void main() {
  test(
    'loads filtered history from the repository when authenticated',
    () async {
      final repository = RecordingHistoryRepository(<HistoryItem>[
        item('1', isSaved: true),
      ]);
      final controller = HistoryController(
        repository: repository,
        auth: FakeAuthController(),
      );
      addTearDown(controller.dispose);

      controller
        ..setQuery('result')
        ..setModeFilter('Academic')
        ..setSavedFilter(true);
      await controller.load();

      expect(repository.lastQuery, 'result');
      expect(repository.lastMode, 'academic');
      expect(repository.lastSaved, isTrue);
      expect(controller.status, HistoryStatus.ready);
      expect(controller.items, hasLength(1));
      expect(controller.filteredItems, hasLength(1));
    },
  ); // test verifies that the controller can load filtered history from repo.

  test('deletes, clears, and toggles saved through the repository', () async {
    final repository = RecordingHistoryRepository(<HistoryItem>[
      item('1'),
      item('2'),
    ]);
    final controller = HistoryController(
      repository: repository,
      auth: FakeAuthController(),
    );
    addTearDown(controller.dispose);
    await controller.load();

    await controller.deleteItem('1');
    expect(repository.deleted, <String>['1']);
    expect(controller.items.map((entry) => entry.id), <String>['2']);

    await controller.setSaved('2', true);
    expect(controller.items.single.isSaved, isTrue);

    await controller.clearAll();
    expect(repository.clearCalls, 1);
    expect(controller.items, isEmpty);
  }); //test verifies that the controller can delete, clear and etc.

  test('guest history persists locally without the account repository', () async {
    final repository = RecordingHistoryRepository(<HistoryItem>[]);
    final localStorage = InMemoryHistoryLocalStorage();
    final auth = FakeAuthController(
      initialStatus: AuthStatus.guest,
      guestId: 'guest-a',
    );
    final controller = HistoryController(
      repository: repository,
      localStorage: localStorage,
      auth: auth,
    );
    addTearDown(controller.dispose);
    await controller.load();

    controller.addItem(item('guest-1', isSaved: true));
    await Future<void>.delayed(Duration.zero);

    expect(localStorage.items['guest:guest-a'], hasLength(1));
    expect(repository.lastQuery, isNull);

    final restored = HistoryController(
      repository: repository,
      localStorage: localStorage,
      auth: auth,
    );
    addTearDown(restored.dispose);
    await restored.load();

    expect(restored.items.single.id, 'guest-1');
    expect(restored.items.single.isSaved, isTrue);
  });
}
