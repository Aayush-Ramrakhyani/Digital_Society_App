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
    setState(() => _loading = true);
    try {
      final data = await ApiService.getNotices();
      if (mounted) {
        setState(() {
          _notices = data;
          _applySearch(_search);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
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

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Scaffold(
      backgroundColor: g.background,
      body: Column(
        children: [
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
                    child: _filtered.isEmpty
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
                                              IconButton(
                                                icon: Icon(
                                                  Icons.delete_outline_rounded,
                                                  color: g.danger,
                                                  size: 20,
                                                ),
                                                onPressed: () => _delete(n),
                                                tooltip: 'Delete',
                                              ),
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
      floatingActionButton: FloatingActionButton.extended(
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
      ),
    );
  }
}
