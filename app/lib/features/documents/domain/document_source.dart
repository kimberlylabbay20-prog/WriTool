enum DocumentSource { imported, created, revised }

extension DocumentSourceX on DocumentSource {
  String get label => switch (this) {
        DocumentSource.imported => 'Imported',
        DocumentSource.created => 'Created here',
        DocumentSource.revised => 'Revised copy',
      };
}
