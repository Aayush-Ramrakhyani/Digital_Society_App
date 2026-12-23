/*
 * committee_notices_tab.dart
 *
 * Committee management view of society notices. Includes live search with clear
 * control, staggered 3D card entrances, shimmer loader, tap-to-read detail
 * modal sheet, and delete confirmation dialog.
 */

import 'package:flutter/material.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'add_notice_page.dart';
import 'widgets/griha_widgets.dart';

class CommitteeNoticesTab extends StatefulWidget {
  final MemberCredential member;
  const CommitteeNoticesTab({super.key, required this.member});

  @override
  State<CommitteeNoticesTab> createState() => CommitteeNoticesTabState();
}

class CommitteeNoticesTabState extends State<CommitteeNoticesTab> {
  final _searchCtrl = TextEditingController();
  List<Notice> _notices = [];
  List<Notice> _filtered = [];
  bool _loading = true;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.getNotices();
      if (mounted) {
        setState(() {
          _notices = data;
          _applySearch(_search);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ApiService.friendlyError(e);
          _loading = false;
        });
      }
    }
  }

  void _applySearch(String q) {
    _search = q;
    final query = q.toLowerCase();
    _filtered = _notices
        .where(
          (n) =>
              n.head.toLowerCase().contains(query) ||
              n.content.toLowerCase().contains(query),
        )
        .toList();
  }

  Future<void> _delete(Notice n) async {
    final g = context.griha;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Notice'),
        content: Text('Delete "${n.head}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: g.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await ApiService.deleteNotice(n.id!);
        load();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Failed to delete'),
              backgroundColor: g.danger,
            ),
          );
        }
      }
    }
  }

  void _editNotice(Notice n) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditNoticeSheet(notice: n, onSaved: load),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final canManage = widget.member.canManageNotices;
    return Scaffold(
      backgroundColor: g.background,
      body: Column(
        children: [
          if (!canManage)
            Container(
              width: double.infinity,
              color: g.warningBg,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.visibility_outlined,
                      size: 16, color: g.warningFg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'View Only · Notices are managed by Secretary & Joint Secretary',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: g.warningFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          GrihaSearchHeader(
            controller: _searchCtrl,
            hintText: 'Search notices...',
            onChanged: (q) => setState(() => _applySearch(q)),
          ),
          Expanded(
            child: _loading
                ? const GrihaShimmerList(itemCount: 4, cardHeight: 118)
                : RefreshIndicator(
                    onRefresh: load,
                    child: _error != null
                        ? GrihaErrorState(message: _error!, onRetry: load)
                        : _filtered.isEmpty
                        ? const GrihaEmptyState(
                            icon: Icons.campaign_outlined,
                            title: 'No notices issued yet',
                            subtitle: 'Tap New Notice below to post an update.',
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(0, 8, 0, 112),
                            itemCount: _filtered.length,
                            itemBuilder: (_, i) {
                              final n = _filtered[i];
                              return Entrance3D(
                                index: i,
                                child: Card(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(18),
                                    onTap: () =>
                                        showNoticeDetailSheet(context, n),
                                    child: Padding(
                                      padding: const EdgeInsets.all(15),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.all(9),
                                                decoration: BoxDecoration(
                                                  color: g.infoBg,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Icon(
                                                  Icons.campaign_rounded,
                                                  color: g.info,
                                                  size: 19,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Text(
                                                  n.head,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 14.5,
                                                    color: g.textPrimary,
                                                  ),
                                                ),
                                              ),
                                              if (canManage) ...[
                                                IconButton(
                                                  icon: Icon(
                                                    Icons.edit_outlined,
                                                    color: g.primary,
                                                    size: 20,
                                                  ),
                                                  onPressed: () =>
                                                      _editNotice(n),
                                                  tooltip: 'Edit',
                                                ),
                                                IconButton(
                                                  icon: Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    color: g.danger,
                                                    size: 20,
                                                  ),
                                                  onPressed: () => _delete(n),
                                                  tooltip: 'Delete',
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            n.content,
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: g.textSecondary,
                                              fontSize: 13,
                                              height: 1.42,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Divider(height: 1, color: g.divider),
                                          const SizedBox(height: 9),
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.calendar_today_rounded,
                                                size: 12,
                                                color: g.textSecondary,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                n.date,
                                                style: AppTheme.tabular(
                                                  TextStyle(
                                                    fontSize: 11.5,
                                                    color: g.textSecondary,
                                                  ),
                                                ),
                                              ),
                                              const Spacer(),
                                              Icon(
                                                Icons.person_rounded,
                                                size: 12,
                                                color: g.textSecondary,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                n.issueBy,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: g.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () async {
                final added = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) =>
                        AddNoticePage(issuedBy: widget.member.familyname),
                  ),
                );
                if (added == true) load();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Notice'),
            )
          : null,
    );
  }
}

class _EditNoticeSheet extends StatefulWidget {
  final Notice notice;
  final VoidCallback onSaved;

  const _EditNoticeSheet({required this.notice, required this.onSaved});

  @override
  State<_EditNoticeSheet> createState() => _EditNoticeSheetState();
}

class _EditNoticeSheetState extends State<_EditNoticeSheet> {
  late final TextEditingController _headCtrl;
  late final TextEditingController _contentCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _headCtrl = TextEditingController(text: widget.notice.head);
    _contentCtrl = TextEditingController(text: widget.notice.content);
  }

  @override
  void dispose() {
    _headCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final head = _headCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (head.isEmpty || content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Heading and content are required')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiService.updateNotice(widget.notice.id!, {
        'head': head,
        'content': content,
      });
      if (!mounted) return;
      Navigator.pop(context);
      widget.onSaved();
      show3DSuccessDialog(
        context,
        title: 'Notice Updated',
        subtitle: 'Updated "$head" for all residents.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed: $e'),
          backgroundColor: context.griha.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Container(
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: g.surfaceBorder),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 22,
      ),
      child: SingleChildScrollView(
        child: Column(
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
            Text('Edit Notice', style: AppTheme.display(context, size: 19)),
            const SizedBox(height: 16),
            TextField(
              controller: _headCtrl,
              decoration: InputDecoration(
                labelText: 'Notice Heading',
                prefixIcon: Icon(Icons.title_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _contentCtrl,
              maxLines: 5,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(
                labelText: 'Content',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Save Changes'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
