/*
 * complaints_tab.dart
 *
 * Shows complaints filed by the resident's household with search, status
 * count chips, staggered 3D card entrances, shimmer loading, and a tap-to-open
 * detail sheet containing a 3-step resolution timeline (including finishDate).
 */

import 'package:flutter/material.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class ComplaintsTab extends StatefulWidget {
  final String houseno;
  const ComplaintsTab({super.key, required this.houseno});

  @override
  State<ComplaintsTab> createState() => ComplaintsTabState();
}

class ComplaintsTabState extends State<ComplaintsTab> {
  final _searchCtrl = TextEditingController();
  List<Complaint> _complaints = [];
  List<Complaint> _filtered = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  String _statusFilter = 'All';

  static const _statuses = ['All', 'Pending', 'In Progress', 'Resolved'];

  void _openEscalateDialog(Complaint c) {
    final g = context.griha;
    final noteCtrl = TextEditingController();
    bool saving = false;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Escalate to Committee'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Flag "${c.title}" for urgent Committee review${c.slaBreached ? ' (SLA Breached)' : ''}.',
                style: TextStyle(fontSize: 13, color: g.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Escalation Reason (optional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: g.danger),
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      try {
                        await ApiService.escalateComplaint(
                          c.id!,
                          note: noteCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        await load();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Complaint escalated to Committee'),
                          ),
                        );
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text(ApiService.friendlyError(e))),
                        );
                      }
                    },
              child: const Text('Escalate Now'),
            ),
          ],
        ),
      ),
    ).whenComplete(noteCtrl.dispose);
  }

  void _openRateDialog(Complaint c) {
    final g = context.griha;
    int stars = c.residentRating ?? 5;
    final reviewCtrl = TextEditingController(text: c.residentReview ?? '');
    bool saving = false;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Rate Resolution'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'How satisfied are you with how "${c.title}" was resolved?',
                  style: TextStyle(fontSize: 13, color: g.textSecondary),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final s = i + 1;
                    return IconButton(
                      onPressed: () => setDialogState(() => stars = s),
                      icon: Icon(
                        s <= stars
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: s <= stars ? g.warning : g.textSecondary,
                      ),
                    );
                  }),
                ),
                TextField(
                  controller: reviewCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Closure Feedback (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      try {
                        await ApiService.rateComplaint(
                          c.id!,
                          rating: stars,
                          review: reviewCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        await load();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Submitted $stars★ resolution rating'),
                          ),
                        );
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text(ApiService.friendlyError(e))),
                        );
                      }
                    },
              child: const Text('Submit Rating'),
            ),
          ],
        ),
      ),
    ).whenComplete(reviewCtrl.dispose);
  }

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
      final data = await ApiService.getMemberComplaints(widget.houseno);
      if (mounted) {
        setState(() {
          _complaints = data;
          _applyFilter();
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

  void _applyFilter() {
    final q = _search.toLowerCase();
    _filtered = _complaints.where((c) {
      final matchSearch = q.isEmpty ||
          c.title.toLowerCase().contains(q) ||
          c.description.toLowerCase().contains(q);
      final matchStatus = _statusFilter == 'All' || c.status == _statusFilter;
      return matchSearch && matchStatus;
    }).toList();
  }

  int _countFor(String status) => status == 'All'
      ? _complaints.length
      : _complaints.where((c) => c.status == status).length;

  Color _statusColor(GrihaThemeColors g, String s) {
    switch (s) {
      case 'Resolved':
        return g.success;
      case 'In Progress':
        return g.warningFg;
      default:
        return g.danger;
    }
  }

  Color _statusBg(GrihaThemeColors g, String s) {
    switch (s) {
      case 'Resolved':
        return g.successBg;
      case 'In Progress':
        return g.warningBg;
      default:
        return g.dangerBg;
    }
  }

  void _openDetail(Complaint c) {
    final g = context.griha;
    final stColor = _statusColor(g, c.status);
    final stBg = _statusBg(g, c.status);
    final isInProgressOrDone =
        c.status == 'In Progress' || c.status == 'Resolved';
    final isDone = c.status == 'Resolved';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        decoration: BoxDecoration(
          color: g.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: g.surfaceBorder),
        ),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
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
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      c.title,
                      style: AppTheme.display(context, size: 19),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GrihaStatusBadge(
                    label: c.status,
                    color: stColor,
                    background: stBg,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  GrihaStatusBadge(
                    label: '${c.priority} Priority',
                    color: c.priority == 'Urgent' || c.priority == 'High'
                        ? g.danger
                        : g.primary,
                    background: c.priority == 'Urgent' || c.priority == 'High'
                        ? g.dangerBg
                        : g.primary.withValues(alpha: 0.12),
                  ),
                  if (c.slaDueDate != null && c.slaDueDate!.isNotEmpty)
                    GrihaStatusBadge(
                      label: c.slaBreached
                          ? 'SLA Breached (${c.slaDueDate})'
                          : 'SLA Due: ${c.slaDueDate}',
                      color: c.slaBreached ? g.danger : g.textSecondary,
                      background: c.slaBreached ? g.dangerBg : g.background,
                    ),
                  if (c.escalated)
                    GrihaStatusBadge(
                      label: 'ESCALATED',
                      color: g.warningFg,
                      background: g.warningBg,
                    ),
                  if (c.residentRating != null)
                    GrihaStatusBadge(
                      label: 'Rated ${c.residentRating}★',
                      color: g.warningFg,
                      background: g.warningBg,
                    ),
                ],
              ),
              if (c.escalated &&
                  c.escalationNote != null &&
                  c.escalationNote!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Escalation note: ${c.escalationNote}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: g.warningFg,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                c.description,
                style: TextStyle(
                  color: g.textSecondary,
                  fontSize: 14,
                  height: 1.55,
                ),
              ),
              if (c.photoUrl != null && c.photoUrl!.isNotEmpty) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    '${ApiService.baseUrl}${c.photoUrl}',
                    height: 160,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text(
                'Resolution Timeline',
                style: AppTheme.display(context, size: 15),
              ),
              const SizedBox(height: 12),
              _TimelineStep(
                title: 'Complaint Filed',
                subtitle: 'Logged on ${c.date} for House ${c.houseno}',
                done: true,
                color: g.primary,
                showConnector: true,
              ),
              _TimelineStep(
                title: 'Committee Review & Action',
                subtitle: (c.action != null && c.action!.isNotEmpty)
                    ? c.action!
                    : 'Awaiting committee action update',
                done: isInProgressOrDone,
                color: g.info,
                showConnector: true,
              ),
              _TimelineStep(
                title: 'Resolved & Feedback',
                subtitle: isDone
                    ? 'Closed on ${c.finishDate ?? c.date}${(c.feedback != null && c.feedback!.isNotEmpty) ? ' · ${c.feedback}' : ''}'
                    : (c.feedback != null && c.feedback!.isNotEmpty)
                        ? c.feedback!
                        : 'Pending final closure',
                done: isDone,
                color: g.success,
                showConnector: false,
              ),
              if (c.id != null && !isDone && !c.escalated) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: g.danger,
                      side: BorderSide(color: g.danger.withValues(alpha: 0.45)),
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                      _openEscalateDialog(c);
                    },
                    icon: const Icon(Icons.priority_high_rounded, size: 17),
                    label: Text(
                      c.slaBreached
                          ? 'Escalate Overdue Issue'
                          : 'Escalate to Committee',
                    ),
                  ),
                ),
              ],
              if (c.id != null && isDone) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _openRateDialog(c);
                    },
                    icon: const Icon(Icons.star_rounded, size: 17),
                    label: Text(
                      c.residentRating != null
                          ? 'Update Your ${c.residentRating}★ Rating'
                          : 'Rate Resolution Satisfaction',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Column(
      children: [
        GrihaSearchHeader(
          controller: _searchCtrl,
          hintText: 'Search your complaints...',
          onChanged: (q) => setState(() {
            _search = q;
            _applyFilter();
          }),
          filters: _statuses,
          selectedFilter: _statusFilter,
          filterLabelBuilder: (s) => '$s (${_countFor(s)})',
          onFilterSelected: (s) => setState(() {
            _statusFilter = s;
            _applyFilter();
          }),
        ),
        Expanded(
          child: _loading
              ? const GrihaShimmerList(itemCount: 4, cardHeight: 118)
              : RefreshIndicator(
                  onRefresh: load,
                  child: _error != null
                      ? GrihaErrorState(message: _error!, onRetry: load)
                      : _filtered.isEmpty
                      ? GrihaEmptyState(
                          icon: Icons.inbox_rounded,
                          title: _complaints.isEmpty
                              ? 'No complaints filed yet'
                              : 'No matching complaints',
                          subtitle: _complaints.isEmpty
                              ? 'Tap + below to report a society issue.'
                              : 'Try clearing your search or status filter.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(0, 8, 0, 108),
                          itemCount: _filtered.length,
                          itemBuilder: (_, i) {
                            final c = _filtered[i];
                            return Entrance3D(
                              index: i,
                              child: _ComplaintCard(
                                complaint: c,
                                statusColor: _statusColor(g, c.status),
                                statusBg: _statusBg(g, c.status),
                                onTap: () => _openDetail(c),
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

class _TimelineStep extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool done;
  final Color color;
  final bool showConnector;

  const _TimelineStep({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.color,
    required this.showConnector,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: done ? color : g.background,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: done ? color : g.divider,
                    width: 2,
                  ),
                ),
                child: done
                    ? const Icon(Icons.check_rounded,
                        size: 13, color: Colors.white)
                    : null,
              ),
              if (showConnector)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: done ? color.withValues(alpha: 0.45) : g.divider,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                      color: done ? g.textPrimary : g.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: g.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComplaintCard extends StatelessWidget {
  final Complaint complaint;
  final Color statusColor;
  final Color statusBg;
  final VoidCallback onTap;

  const _ComplaintCard({
    required this.complaint,
    required this.statusColor,
    required this.statusBg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: statusColor, width: 4),
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      complaint.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: g.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GrihaStatusBadge(
                    label: complaint.status,
                    color: statusColor,
                    background: statusBg,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                complaint.description,
                style: TextStyle(
                  color: g.textSecondary,
                  fontSize: 13,
                  height: 1.42,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.calendar_today_rounded,
                      size: 13, color: g.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    complaint.date,
                    style: AppTheme.tabular(
                      TextStyle(fontSize: 12, color: g.textSecondary),
                    ),
                  ),
                  if (complaint.escalated || complaint.slaBreached) ...[
                    const SizedBox(width: 8),
                    GrihaStatusBadge(
                      label: complaint.escalated ? 'ESCALATED' : 'SLA DUE',
                      color:
                          complaint.escalated ? g.warningFg : g.danger,
                      background:
                          complaint.escalated ? g.warningBg : g.dangerBg,
                    ),
                  ] else if (complaint.residentRating != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${complaint.residentRating}★',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: g.warningFg,
                      ),
                    ),
                  ],
                  if (complaint.finishDate != null &&
                      complaint.finishDate!.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Icon(Icons.task_alt_rounded, size: 13, color: g.success),
                    const SizedBox(width: 4),
                    Text(
                      complaint.finishDate!,
                      style: AppTheme.tabular(
                        TextStyle(fontSize: 12, color: g.success),
                      ),
                    ),
                  ],
                  if (complaint.photoUrl != null &&
                      complaint.photoUrl!.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Icon(Icons.photo_camera_rounded, size: 13, color: g.info),
                    const SizedBox(width: 3),
                    Text(
                      'Photo',
                      style: TextStyle(fontSize: 11.5, color: g.info),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    'Timeline',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: g.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 15, color: g.primary),
                ],
              ),
              if (complaint.action != null &&
                  complaint.action!.isNotEmpty) ...[
                Divider(height: 18, color: g.divider),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.engineering_rounded, size: 16, color: g.info),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Action: ${complaint.action}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: g.info),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
