/*
 * document_vault_view.dart
 *
 * Feature 3: Society Document Vault / Bylaws Repository.
 * Embedded inside CommunityHubBody:
 * - Residents & Committee can search documents, filter by category (Bylaws,
 *   AGM Minutes, NOC Forms, Audit Reports, Circulars), preview images in-app,
 *   and open/download files via the system viewer.
 * - Committee members can upload local files or compose quick text circulars
 *   into the vault and delete obsolete documents.
 */

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'utils/file_bytes_stub.dart'
    if (dart.library.io) 'utils/file_bytes_io.dart';
import 'widgets/griha_widgets.dart';

const List<String> _kDocCategories = [
  'Bylaws',
  'AGM Minutes',
  'NOC Forms',
  'Audit Reports',
  'Circulars',
];

class DocumentVaultView extends StatefulWidget {
  final MemberCredential member;
  const DocumentVaultView({super.key, required this.member});

  @override
  State<DocumentVaultView> createState() => _DocumentVaultViewState();
}

class _DocumentVaultViewState extends State<DocumentVaultView> {
  final _searchCtrl = TextEditingController();
  List<SocietyDocument> _docs = [];
  bool _loading = true;
  String? _error;
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ApiService.getDocuments(
        category: _selectedCategory == 'All' ? null : _selectedCategory,
      );
      if (!mounted) return;
      setState(() {
        _docs = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiService.friendlyError(e);
        _loading = false;
      });
    }
  }

  List<SocietyDocument> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _docs;
    return _docs.where((d) {
      return d.title.toLowerCase().contains(q) ||
          d.category.toLowerCase().contains(q) ||
          d.fileName.toLowerCase().contains(q) ||
          d.description.toLowerCase().contains(q) ||
          d.uploadedBy.toLowerCase().contains(q);
    }).toList();
  }

  IconData _fileIcon(SocietyDocument doc) {
    final lower = doc.fileName.toLowerCase();
    if (doc.isImage) return Icons.image_rounded;
    if (lower.endsWith('.pdf')) return Icons.picture_as_pdf_rounded;
    if (lower.endsWith('.txt')) return Icons.article_rounded;
    return Icons.description_rounded;
  }

  Future<void> _openDocument(SocietyDocument doc) async {
    final fullUrl = '${ApiService.baseUrl}${doc.fileUrl}';
    if (doc.isImage) {
      final g = context.griha;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: g.surface,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        doc.title,
                        style: AppTheme.display(ctx, size: 16),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: InteractiveViewer(
                    child: Image.network(
                      fullUrl,
                      fit: BoxFit.contain,
                      height: 300,
                      errorBuilder: (_, __, ___) => Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Unable to preview image inside app.',
                          style: TextStyle(color: g.textSecondary),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final uri = Uri.parse(fullUrl);
                      await launchUrl(uri,
                          mode: LaunchMode.externalApplication);
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Open File'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    final uri = Uri.parse(fullUrl);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Open document at: $fullUrl')),
      );
    }
  }

  Future<void> _confirmDelete(SocietyDocument doc) async {
    final g = context.griha;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Document?'),
        content: Text('Remove "${doc.title}" from the society document vault?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: g.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ApiService.deleteDocument(doc.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted "${doc.title}"')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiService.friendlyError(e)),
          backgroundColor: g.danger,
        ),
      );
    }
  }

  void _openUploadSheet() {
    final g = context.griha;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final pathCtrl = TextEditingController();
    final memoCtrl = TextEditingController();
    final auditOnly =
        !widget.member.canManageAllDocuments && widget.member.isTreasurer;
    final allowedCats = auditOnly ? const ['Audit Reports'] : _kDocCategories;
    String category = allowedCats.first;
    bool composeTextMode = false;
    Uint8List? pickedBytes;
    String? pickedName;
    bool saving = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: g.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: g.surfaceBorder),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: g.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Upload to Document Vault',
                  style: AppTheme.display(ctx, size: 19),
                ),
                Text(
                  auditOnly
                      ? 'Treasurer uploads financial & Audit Reports; Bylaws require Secretary or Chairman'
                      : 'Publish bylaws, AGM minutes, NOC forms & circulars for residents',
                  style: TextStyle(fontSize: 12, color: g.textSecondary),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: 'Document Title',
                    hintText: 'e.g. Society Model Bylaws 2026',
                    prefixIcon: Icon(Icons.title_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: allowedCats.map((cat) {
                    return ChoiceChip(
                      label: Text(cat),
                      selected: category == cat,
                      onSelected: (_) => setModalState(() => category = cat),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Summary / Description (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: composeTextMode,
                  onChanged: (v) => setModalState(() => composeTextMode = v),
                  title: const Text(
                    'Compose text document (.txt) directly',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                ),
                if (composeTextMode)
                  TextField(
                    controller: memoCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Document Content',
                      hintText: 'Paste bylaws clause, NOC form text, or minutes...',
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: pathCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Local File Path',
                            hintText: 'PDF, PNG, JPG, TXT, DOCX (max 10 MB)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () async {
                          final p = pathCtrl.text.trim();
                          if (p.isEmpty) return;
                          final data = await readLocalFileBytes(p);
                          if (!ctx.mounted) return;
                          if (data == null || data.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text('File not found or unreadable'),
                              ),
                            );
                            return;
                          }
                          final name = p.split(RegExp(r'[/\\]')).last;
                          setModalState(() {
                            pickedBytes = data;
                            pickedName = name.isEmpty ? 'document.pdf' : name;
                          });
                        },
                        child: const Text('Load File'),
                      ),
                    ],
                  ),
                  if (pickedName != null && pickedBytes != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Attached: $pickedName (${(pickedBytes!.length / 1024).toStringAsFixed(1)} KB)',
                        style: TextStyle(
                          fontSize: 12,
                          color: g.success,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            final t = titleCtrl.text.trim();
                            if (t.isEmpty) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Title is required'),
                                ),
                              );
                              return;
                            }
                            Uint8List? bytesToSend;
                            String filenameToSend;
                            if (composeTextMode) {
                              final txt = memoCtrl.text.trim();
                              if (txt.isEmpty) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                    content: Text('Enter document content'),
                                  ),
                                );
                                return;
                              }
                              bytesToSend = Uint8List.fromList(utf8.encode(txt));
                              final slug = t
                                  .toLowerCase()
                                  .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
                                  .replaceAll(RegExp(r'^_+|_+$'), '');
                              filenameToSend =
                                  '${slug.isEmpty ? 'document' : slug}.txt';
                            } else {
                              if (pickedBytes == null || pickedName == null) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Load a file first or switch to text mode',
                                    ),
                                  ),
                                );
                                return;
                              }
                              bytesToSend = pickedBytes;
                              filenameToSend = pickedName!;
                            }

                            setModalState(() => saving = true);
                            try {
                              await ApiService.uploadDocument(
                                title: t,
                                category: category,
                                description: descCtrl.text,
                                bytes: bytesToSend!,
                                filename: filenameToSend,
                              );
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (!ctx.mounted) return;
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(ApiService.friendlyError(e)),
                                  backgroundColor: g.danger,
                                ),
                              );
                            }
                          },
                    icon: const Icon(Icons.upload_file_rounded),
                    label: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Publish Document'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      descCtrl.dispose();
      pathCtrl.dispose();
      memoCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final items = _filtered;

    return Column(
      children: [
        GrihaSearchHeader(
          controller: _searchCtrl,
          hintText: 'Search bylaws, AGM minutes, forms...',
          onChanged: (_) => setState(() {}),
          trailingAction: widget.member.canManageAuditDocuments
              ? Tooltip(
                  message: widget.member.isTreasurer &&
                          !widget.member.canManageAllDocuments
                      ? 'Upload Audit Report'
                      : 'Upload document',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _openUploadSheet,
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: g.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.upload_file_rounded,
                          color: g.primary, size: 20),
                    ),
                  ),
                )
              : null,
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              for (final cat in ['All', ..._kDocCategories]) ...[
                ChoiceChip(
                  label: Text(cat),
                  selected: _selectedCategory == cat,
                  onSelected: (_) {
                    if (_selectedCategory == cat) return;
                    setState(() => _selectedCategory = cat);
                    _load();
                  },
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const GrihaShimmerList(itemCount: 3, cardHeight: 104)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _error != null
                      ? GrihaErrorState(message: _error!, onRetry: _load)
                      : items.isEmpty
                          ? GrihaEmptyState(
                              icon: Icons.folder_open_rounded,
                              title: 'No documents in vault',
                              subtitle: widget.member.isCommittee
                                  ? 'Tap the upload icon above to publish society bylaws or forms.'
                                  : 'Society bylaws and AGM records will appear here once uploaded.',
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
                              itemCount: items.length,
                              itemBuilder: (_, i) {
                                final d = items[i];
                                return Entrance3D(
                                  index: i,
                                  child: Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    child: ListTile(
                                      contentPadding:
                                          const EdgeInsets.fromLTRB(
                                        14,
                                        10,
                                        10,
                                        10,
                                      ),
                                      leading: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: g.accentSoft,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Icon(
                                          _fileIcon(d),
                                          color: g.accent,
                                          size: 22,
                                        ),
                                      ),
                                      title: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              d.title,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                                color: g.textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          GrihaStatusBadge(
                                            label: d.category,
                                            color: g.primary,
                                            background: g.primary
                                                .withValues(alpha: 0.12),
                                          ),
                                        ],
                                      ),
                                      subtitle: Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (d.description.isNotEmpty)
                                              Text(
                                                d.description,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: g.textPrimary,
                                                ),
                                              ),
                                            Text(
                                              '${d.fileName}'
                                              '${d.formattedSize.isNotEmpty ? ' · ${d.formattedSize}' : ''}'
                                              ' · ${d.createdAt}',
                                              style: AppTheme.tabular(
                                                TextStyle(
                                                  fontSize: 11.5,
                                                  color: g.textSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: d.isImage
                                                ? 'Preview'
                                                : 'Open / Download',
                                            icon: Icon(
                                              d.isImage
                                                  ? Icons.visibility_rounded
                                                  : Icons.download_rounded,
                                              color: g.primary,
                                            ),
                                            onPressed: () => _openDocument(d),
                                          ),
                                          if (widget.member.canManageAllDocuments ||
                                              (widget.member.isTreasurer &&
                                                  d.category == 'Audit Reports'))
                                            IconButton(
                                              tooltip: 'Delete document',
                                              icon: Icon(
                                                Icons.delete_outline_rounded,
                                                color: g.danger,
                                                size: 19,
                                              ),
                                              onPressed: () =>
                                                  _confirmDelete(d),
                                            ),
                                        ],
                                      ),
                                      onTap: () => _openDocument(d),
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
        ),
      ],
    );
  }
}
