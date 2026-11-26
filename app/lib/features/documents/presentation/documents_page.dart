import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_modules.dart';
import '../../../core/navigation/app_navigation_controller.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/info_banner.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../paraphrasing/presentation/state/paraphrasing_controller.dart';
import '../domain/document_item.dart';
import 'state/documents_controller.dart';

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key});

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  final TextEditingController _searchController = TextEditingController();
  bool _isExporting = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DocumentsController>();
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const PageHeader(
            title: 'Document center',
            subtitle: 'Import, create, and manage your writing files.',
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              FilledButton.icon(
                onPressed: controller.isImporting
                    ? null
                    : () => _showCreateDialog(controller),
                icon: const Icon(Icons.add_outlined),
                label: const Text('New document'),
              ),
              FilledButton.icon(
                onPressed: controller.isImporting ? null : controller.importFiles,
                icon: const Icon(Icons.file_upload_outlined),
                label: const Text('Import files'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (controller.error != null) ...<Widget>[
            InfoBanner(message: controller.error!, icon: Icons.error_outline),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (controller.notice != null) ...<Widget>[
            InfoBanner(message: controller.notice!, icon: Icons.info_outline),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (controller.isImporting || controller.isProcessing)
            LoadingStateView(
              message: controller.isProcessing
                  ? 'Processing document sections...'
                  : 'Reading selected files...',
            )
          else ...<Widget>[
            _searchAndSort(controller, theme),
            const SizedBox(height: AppSpacing.md),
            if (controller.documents.isEmpty)
              AppCard(
                child: EmptyStateView(
                  icon: Icons.description_outlined,
                  title: 'No documents yet',
                  message: 'Import a TXT or DOCX file, or create a new document.',
                  action: FilledButton.icon(
                    onPressed: controller.importFiles,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('Import files'),
                  ),
                ),
              )
            else if (controller.visibleDocuments.isEmpty)
              AppCard(
                child: EmptyStateView(
                  icon: Icons.search_off_outlined,
                  title: 'No matching documents',
                  message: 'Try another name or clear the search.',
                  action: OutlinedButton.icon(
                    onPressed: () {
                      _searchController.clear();
                      controller.clearQuery();
                    },
                    icon: const Icon(Icons.close_outlined),
                    label: const Text('Clear search'),
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final list = _documentList(context, controller, theme);
                  final preview = _previewPanel(context, controller, theme);
                  if (constraints.maxWidth >= 1000) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(flex: 3, child: list),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(flex: 2, child: preview),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      list,
                      const SizedBox(height: AppSpacing.md),
                      preview,
                    ],
                  );
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _searchAndSort(DocumentsController controller, ThemeData theme) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final search = SizedBox(
          width: constraints.maxWidth >= 700 ? 360 : constraints.maxWidth,
          child: TextField(
            key: const Key('documents-search-field'),
            controller: _searchController,
            onChanged: controller.setQuery,
            decoration: InputDecoration(
              hintText: 'Search documents by name',
              prefixIcon: const Icon(Icons.search_outlined),
              suffixIcon: controller.query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_outlined),
                      onPressed: () {
                        _searchController.clear();
                        controller.clearQuery();
                      },
                    ),
            ),
          ),
        );
        final sort = SizedBox(
          width: constraints.maxWidth >= 700 ? 220 : constraints.maxWidth,
          child: DropdownButtonFormField<DocumentsSort>(
            key: const Key('documents-sort-field'),
            initialValue: controller.sort,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Sort by'),
            items: const <DropdownMenuItem<DocumentsSort>>[
              DropdownMenuItem<DocumentsSort>(
                value: DocumentsSort.modified,
                child: Text('Recently modified'),
              ),
              DropdownMenuItem<DocumentsSort>(
                value: DocumentsSort.name,
                child: Text('Name'),
              ),
            ],
            onChanged: (value) {
              if (value != null) controller.setSort(value);
            },
          ),
        );
        final count = Text(
          '${controller.visibleDocuments.length} of ${controller.documents.length} documents',
          style: theme.textTheme.bodyMedium,
        );
        if (constraints.maxWidth >= 700) {
          return Row(
            children: <Widget>[
              Expanded(child: search),
              const SizedBox(width: AppSpacing.sm),
              sort,
              const SizedBox(width: AppSpacing.sm),
              count,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            search,
            const SizedBox(height: AppSpacing.sm),
            sort,
            const SizedBox(height: AppSpacing.sm),
            count,
          ],
        );
      },
    );
  }

  Widget _documentList(
    BuildContext context,
    DocumentsController controller,
    ThemeData theme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SectionHeader(title: 'Documents'),
        const SizedBox(height: AppSpacing.sm),
        for (final document in controller.visibleDocuments)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              onTap: () => controller.selectDocument(document.id),
              child: Row(
                children: <Widget>[
                  Icon(
                    document.format == DocumentFormat.txt
                        ? Icons.text_snippet_outlined
                        : Icons.description_outlined,
                    color: controller.selected?.id == document.id
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(document.name, style: theme.textTheme.titleLarge),
                        Text(
                          '${document.source.label} · ${document.format.name.toUpperCase()} · ${_formatSize(document.sizeBytes)}',
                          style: theme.textTheme.bodyMedium,
                        ),
                        Text(
                          'Modified ${_formatDate(document.modifiedAt)}',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Document actions',
                    onSelected: (value) {
                      if (value == 'rename') {
                        _showRenameDialog(controller, document);
                      } else if (value == 'delete') {
                        _confirmDelete(controller, document);
                      }
                    },
                    itemBuilder: (BuildContext context) =>
                        const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'rename',
                        child: Text('Rename'),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _previewPanel(
    BuildContext context,
    DocumentsController controller,
    ThemeData theme,
  ) {
    final document = controller.selected;
    final canExport = document != null &&
        document.hasPreview &&
        !_isExporting &&
        !controller.isProcessing;
    final canProcess = document != null &&
        document.hasPreview &&
        (document.source == DocumentSource.imported || document.sourceId != null);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(
            title: document?.name ?? 'Document preview',
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  tooltip: 'Export as TXT',
                  icon: const Icon(Icons.text_snippet_outlined),
                  onPressed: canExport
                      ? () => _export(controller, DocumentFormat.txt)
                      : null,
                ),
                IconButton(
                  tooltip: 'Export as DOCX',
                  icon: const Icon(Icons.file_download_outlined),
                  onPressed: canExport
                      ? () => _export(controller, DocumentFormat.docx)
                      : null,
                ),
              ],
            ),
          ),
          if (document != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${document.source.label} · Modified ${_formatDate(document.modifiedAt)}',
              style: theme.textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (document == null)
            const EmptyStateView(
              compact: true,
              icon: Icons.preview_outlined,
              title: 'Select a document',
              message: 'Choose a document to preview its text here.',
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: SingleChildScrollView(
                child: SelectableText(
                  document.previewText,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          if (document != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () => _continueEditing(document),
                  icon: const Icon(Icons.open_in_new_outlined),
                  label: const Text('Continue in workspace'),
                ),
                FilledButton.icon(
                  onPressed: canProcess && !controller.isProcessing
                      ? () => _process(controller)
                      : null,
                  icon: const Icon(Icons.auto_fix_high_outlined),
                  label: Text(
                    controller.isProcessing
                        ? 'Processing...'
                        : 'Process with selected style',
                  ),
                ),
              ],
            ),
            for (final warning in document.warnings) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              InfoBanner(message: warning, icon: Icons.info_outline),
            ],
            if (document.failedChunks.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                '${document.failedChunks.length} section(s) kept their original text.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
          if (_isExporting) const LinearProgressIndicator(),
        ],
      ),
    );
  }

  void _continueEditing(DocumentItem document) {
    final writing = context.read<ParaphrasingController>();
    writing.openText(document.previewText, mode: writing.mode);
    context.read<AppNavigationController>().goTo(AppModule.paraphrasing);
  }

  Future<void> _process(DocumentsController controller) async {
    final writing = context.read<ParaphrasingController>();
    final saved = await controller.processSelected(
      mode: writing.mode,
      strength: writing.strength,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Revised copy saved in the Document Center.'
              : controller.error ?? 'The document could not be processed.',
        ),
      ),
    );
  }

  Future<void> _export(
    DocumentsController controller,
    DocumentFormat format,
  ) async {
    setState(() => _isExporting = true);
    try {
      final directory = await getApplicationDocumentsDirectory();
      final path = await controller.exportSelected(directory.path, format);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            path == null
                ? controller.error ?? 'The document could not be exported.'
                : 'Exported document to $path',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The document could not be exported.')),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _showCreateDialog(DocumentsController controller) async {
    final nameController = TextEditingController(text: 'Untitled document.txt');
    final textController = TextEditingController();
    DocumentFormat format = DocumentFormat.txt;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('New document'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  key: const Key('new-document-name-field'),
                  controller: nameController,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Document name'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  key: const Key('new-document-text-field'),
                  controller: textController,
                  minLines: 5,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Text',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<DocumentFormat>(
                  initialValue: format,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Format'),
                  items: const <DropdownMenuItem<DocumentFormat>>[
                    DropdownMenuItem<DocumentFormat>(
                      value: DocumentFormat.txt,
                      child: Text('TXT'),
                    ),
                    DropdownMenuItem<DocumentFormat>(
                      value: DocumentFormat.docx,
                      child: Text('DOCX'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) format = value;
                  },
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Save document'),
            ),
          ],
        );
      },
    );

    final name = nameController.text;
    final text = textController.text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      nameController.dispose();
      textController.dispose();
    });
    if (confirmed != true || !mounted) return;

    final saved = await controller.createDocument(
      name: name,
      text: text,
      format: format,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Document saved in the Document Center.'
              : controller.error ?? 'The document could not be saved.',
        ),
      ),
    );
  }

  Future<void> _showRenameDialog(
    DocumentsController controller,
    DocumentItem document,
  ) async {
    final nameController = TextEditingController(text: document.name);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Rename document'),
          content: TextField(
            key: const Key('rename-document-name-field'),
            controller: nameController,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Document name'),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Rename'),
            ),
          ],
        );
      },
    );
    final name = nameController.text;
    nameController.dispose();
    if (confirmed != true || !mounted) return;

    final saved = await controller.renameDocument(document.id, name);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved ? 'Document renamed.' : controller.error ?? 'Rename failed.',
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    DocumentsController controller,
    DocumentItem document,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Delete document?'),
          content: Text(
            '“${document.name}” will be removed from the Document Center. '
            'The original file on this device is not changed.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    final removed = await controller.removeDocument(document.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          removed
              ? 'Document removed from the Document Center.'
              : controller.error ?? 'The document could not be removed.',
        ),
      ),
    );
  }

  String _formatDate(DateTime value) =>
      value.toLocal().toString().split('.').first;

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} kB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
