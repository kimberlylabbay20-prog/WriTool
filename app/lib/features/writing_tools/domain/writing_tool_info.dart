import 'package:flutter/material.dart';

enum WritingToolStatus { ready, planned }

class WritingToolInfo {
  const WritingToolInfo({
    required this.key,
    required this.label,
    required this.icon,
    required this.description,
    this.status = WritingToolStatus.ready,
  });

  final String key;
  final String label;
  final IconData icon;
  final String description;
  final WritingToolStatus status;

  bool get isReady => status == WritingToolStatus.ready;
}

class WritingToolsCatalog {
  static const List<WritingToolInfo> tools = <WritingToolInfo>[
    WritingToolInfo(
      key: 'Grammar',
      label: 'Grammar improvement',
      icon: Icons.spellcheck_outlined,
      description: 'Correct grammar while keeping your original meaning.',
    ),
    WritingToolInfo(
      key: 'Summarize',
      label: 'Summarization',
      icon: Icons.summarize_outlined,
      description: 'Condense a passage into short and detailed summaries.',
    ),
    WritingToolInfo(
      key: 'Sentences',
      label: 'Sentence rewriting',
      icon: Icons.edit_note_outlined,
      description: 'Rewrite one sentence and compare alternative wording.',
    ),
    WritingToolInfo(
      key: 'Vocabulary',
      label: 'Vocabulary enhancement',
      icon: Icons.auto_stories_outlined,
      description: 'Suggest clearer word choices for your draft.',
    ),
    WritingToolInfo(
      key: 'Tone',
      label: 'Tone adjustment',
      icon: Icons.tune,
      description: 'Adapt your writing to a selected tone.',
    ),
    WritingToolInfo(
      key: 'Compare',
      label: 'Text comparison',
      icon: Icons.compare_arrows_outlined,
      description: 'Highlight meaningful changes between two versions.',
    ),
  ];

  static const List<String> toolKeys = <String>[
    'Grammar',
    'Summarize',
    'Sentences',
    'Vocabulary',
    'Tone',
    'Compare',
  ];

  static WritingToolInfo forTool(String key) {
    for (final tool in tools) {
      if (tool.key == key) return tool;
    }
    return tools.first;
  }

  static int get readyCount => tools.where((tool) => tool.isReady).length;
}
