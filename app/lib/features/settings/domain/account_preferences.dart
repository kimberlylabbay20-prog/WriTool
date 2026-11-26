class AccountPreferences {
  const AccountPreferences({
    required this.saveHistory,
    required this.keepDocuments,
  });

  final bool saveHistory;
  final bool keepDocuments;

  factory AccountPreferences.fromJson(Map<String, dynamic> json) =>
      AccountPreferences(
        saveHistory: json['save_history'] as bool? ?? true,
        keepDocuments: json['keep_documents'] as bool? ?? true,
      );

  Map<String, bool> toJson() => <String, bool>{
        'save_history': saveHistory,
        'keep_documents': keepDocuments,
      };
}
