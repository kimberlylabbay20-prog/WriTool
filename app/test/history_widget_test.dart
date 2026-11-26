import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paraphrase_me/core/constants/app_modules.dart';
import 'package:paraphrase_me/features/history/data/history_repository.dart';
import 'package:paraphrase_me/features/history/domain/history_item.dart';

import 'helpers.dart';

class MutableHistoryRepository extends HistoryRepository {
  MutableHistoryRepository(this.items);

  final List<HistoryItem> items;
  final List<String> deleted = <String>[];

  @override
  Future<HistoryResult> load({
    String query = '',
    String? mode,
    bool? saved,
    int limit = HistoryRepository.defaultLimit,
    int offset = 0,
  }) async {
    final visible = items.where((item) => saved == null || item.isSaved == saved).toList();
    return HistoryResult(
      items: visible,
      total: visible.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<void> delete(String id) async {
    deleted.add(id);
    items.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> clearAll() async => items.clear();

  @override
  Future<HistoryItem> setSaved(String id, bool isSaved) async {
    final index = items.indexWhere((item) => item.id == id);
    final updated = items[index].copyWith(isSaved: isSaved);
    items[index] = updated;
    return updated;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('history explains retention and supports saved filters and delete',
      (WidgetTester tester) async {
    final repository = MutableHistoryRepository(<HistoryItem>[
      HistoryItem(
        id: 'saved-1',
        originalText: 'Original draft',
        rewrittenText: 'Saved polished draft',
        mode: 'formal',
        createdAt: DateTime(2026),
        isSaved: true,
      ),
      HistoryItem(
        id: 'other-2',
        originalText: 'Another draft',
        rewrittenText: 'Unsaved result',
        mode: 'simple',
        createdAt: DateTime(2026),
      ),
    ]);
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(authenticatedApp(history: repository));
    await tester.pumpAndSettle();

    final navigation = find.byType(NavigationRail);
    await tester.tap(
      find.descendant(
        of: navigation,
        matching: find.text(AppModule.history.label),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Results stay in your account until you delete them or delete your account; '
        'imported document files are never stored.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('history-saved-filter-all')), findsOneWidget);
    expect(find.byKey(const Key('history-delete-saved-1')), findsOneWidget);
    expect(find.byKey(const Key('history-delete-other-2')), findsOneWidget);

    await tester.tap(find.text('Saved only'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-delete-saved-1')), findsOneWidget);
    expect(find.byKey(const Key('history-delete-other-2')), findsNothing);

    await tester.tap(find.text('All results'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('history-delete-saved-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('history-delete-saved-1')));
    await tester.pumpAndSettle();

    expect(repository.deleted, <String>['saved-1']);
    expect(find.byKey(const Key('history-delete-saved-1')), findsNothing);
  });
}
