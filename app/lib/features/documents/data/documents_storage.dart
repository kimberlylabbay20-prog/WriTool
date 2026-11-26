import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/document_item.dart';

abstract class DocumentsStorage {
  Future<List<DocumentItem>> load({String scope = ''});
  Future<void> save(List<DocumentItem> documents, {String scope = ''});
}

class SharedPreferencesDocumentsStorage implements DocumentsStorage {
  static const String storageKey = 'document_center_v1';

  @override
  Future<List<DocumentItem>> load({String scope = ''}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_key(scope)) ?? const <String>[];
      final documents = <DocumentItem>[];
      for (final value in stored) {
        final decoded = jsonDecode(value);
        if (decoded is Map<String, dynamic>) {
          documents.add(DocumentItem.fromJson(decoded));
        }
      }
      return documents;
    } catch (_) {
      return <DocumentItem>[];
    }
  }

  @override
  Future<void> save(List<DocumentItem> documents, {String scope = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key(scope),
      documents.map((document) => jsonEncode(document.toJson())).toList(),
    );
  }

  String _key(String scope) => scope.isEmpty ? storageKey : '${storageKey}_$scope';
}
