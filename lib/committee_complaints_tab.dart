/*
 * committee_complaints_tab.dart
 *
 * Committee view of all society-wide complaints with live search + clear
 * controller, status count chips, staggered 3D card entrances, shimmer loader,
 * and an updated resolution bottom sheet with 3D success confirmation.
 */

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class CommitteeComplaintsTab extends StatefulWidget {
  final MemberCredential? member;
  const CommitteeComplaintsTab({super.key, this.member});

  @override
  State<CommitteeComplaintsTab> createState() =>
      CommitteeComplaintsTabState();
}

class CommitteeComplaintsTabState extends State<CommitteeComplaintsTab> {
  final _searchCtrl = TextEditingController();
  bool get _canManage => widget.member?.canManageComplaints ?? true;
  List<Complaint> _complaints = [];
  List<Complaint> _filtered = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  String _statusFilter = 'All';

  static const _statuses = [
    'All',
    'Escalated',
    'Pending',
    'In Progress',
    'Resolved',
  ];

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

  void setStatusFilter(String status) {
    setState(() {
      _statusFilter = status;
      _applyFilter();
    });
  }

  Future<void> load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.getComplaints();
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
          c.houseno.toLowerCase().contains(q) ||
          c.description.toLowerCase().contains(q);
      final matchStatus = _statusFilter == 'All' ||
          (_statusFilter == 'Escalated'
              ? (c.escalated || c.slaBreached)
              : c.status == _statusFilter);
      return matchSearch && matchStatus;
    }).toList();
  }

  int _countFor(String status) {
    if (status == 'All') return _complaints.length;
    if (status == 'Escalated') {
      return _complaints.where((c) => c.escalated || c.slaBreached).length;
    }
    return _complaints.where((c) => c.status == status).length;
  }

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

  void _openUpdate(Complaint c) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UpdateSheet(
        complaint: c,
        readOnly: !_canManage,
        onSaved: load,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Column(
      children: [
        if (!_canManage)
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
                    'View Only · Complaints are triaged by Secretary, Joint Sec & Facility',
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
          hintText: 'Search complaint or house no...',
          onChanged: (q) => setState(() {
            _search = q;
            _applyFilter();
          }),
          filters: _statuses,
          selectedFilter: _statusFilter,
          filterLabelBuilder: (s) => '$s (${_countFor(s)})',
          onFilterSelected: (s) => setStatusFilter(s),
        ),
        Expanded(
          child: _loading
              ? const GrihaShimmerList(itemCount: 4, cardHeight: 120)
              : RefreshIndicator(
                  onRefresh: load,
                  child: _error != null
                      ? GrihaErrorState(message: _error!, onRetry: load)
                      : _filtered.isEmpty
                      ? GrihaEmptyState(
                          icon: Icons.inbox_rounded,
                          title: 'No complaints found',
                          subtitle: _search.isNotEmpty || _statusFilter != 'All'
                              ? 'Try clearing your search or changing status filters.'
                              : 'No resident complaints logged yet.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(0, 8, 0, 108),
                          itemCount: _filtered.length,
                          itemBuilder: (_, i) {
                            final c = _filtered[i];
                            final stColor = _statusColor(g, c.status);
                            final stBg = _statusBg(g, c.status);
                            return Entrance3D(
                              index: i,
                              child: Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: () => _openUpdate(c),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      border: Border(
                                        left: BorderSide(
                                            color: stColor, width: 4),
                                      ),
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    padding: const EdgeInsets.all(15),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 9,
                                                      vertical: 4),
                                              decoration: BoxDecoration(
                                                color: g.primary
                                                    .withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                'House ${c.houseno}',
                                                style: AppTheme.tabular(
                                                  TextStyle(
                                                    color: g.primary,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const Spacer(),
                                            if (c.escalated || c.slaBreached) ...[
                                              GrihaStatusBadge(
                                                label: c.escalated
                                                    ? 'ESCALATED'
                                                    : 'SLA BREACHED',
                                                color: c.escalated
                                                    ? g.warningFg
                                                    : g.danger,
                                                background: c.escalated
                                                    ? g.warningBg
                                                    : g.dangerBg,
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            GrihaStatusBadge(
                                              label: c.status,
                                              color: stColor,
                                              background: stBg,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 9),
                                        Text(
                                          c.title,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14.5,
                                            color: g.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          c.description,
                                          style: TextStyle(
                                            color: g.textSecondary,
                                            fontSize: 13,
                                            height: 1.38,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Icon(Icons.calendar_today_rounded,
                                                size: 12,
                                                color: g.textSecondary),
                                            const SizedBox(width: 4),
                                            Text(
                                              c.date,
                                              style: AppTheme.tabular(
                                                TextStyle(
                                                  fontSize: 11.5,
                                                  color: g.textSecondary,
                                                ),
                                              ),
                                            ),
                                            if (c.finishDate != null &&
                                                c.finishDate!.isNotEmpty) ...[
                                              const SizedBox(width: 10),
                                              Icon(Icons.task_alt_rounded,
                                                  size: 12, color: g.success),
                                              const SizedBox(width: 3),
                                              Text(
                                                c.finishDate!,
                                                style: AppTheme.tabular(
                                                  TextStyle(
                                                    fontSize: 11.5,
                                                    color: g.success,
                                                  ),
                                                ),
                                              ),
                                            ],
                                            if (c.residentRating != null) ...[
                                              const SizedBox(width: 8),
                                              Icon(Icons.star_rounded,
                                                  size: 13, color: g.warning),
                                              const SizedBox(width: 2),
                                              Text(
                                                '${c.residentRating}★',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: g.warningFg,
                                                ),
                                              ),
                                            ],
                                            const Spacer(),
                                            Text(
                                              _canManage ? 'Update' : 'Details',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: g.primary,
                                              ),
                                            ),
                                            Icon(Icons.chevron_right_rounded,
                                                size: 15, color: g.primary),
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
    );
  }
}

class _UpdateSheet extends StatefulWidget {
  final Complaint complaint;
  final bool readOnly;
  final VoidCallback onSaved;
  const _UpdateSheet({
    required this.complaint,
    this.readOnly = false,
    required this.onSaved,
  });

  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  late String _status;
  final _actionCtrl = TextEditingController();
  final _feedbackCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.complaint.status;
    _actionCtrl.text = widget.complaint.action ?? '';
    _feedbackCtrl.text = widget.complaint.feedback ?? '';
  }

  @override
  void dispose() {
    _actionCtrl.dispose();
    _feedbackCtrl.dispose();
    super.dispose();
  }

  Color _chipBg(GrihaThemeColors g, String s) {
    switch (s) {
      case 'Resolved':
        return g.successBg;
      case 'In Progress':
        return g.warningBg;
      default:
        return g.dangerBg;
    }
  }

  Color _chipFg(GrihaThemeColors g, String s) {
    switch (s) {
      case 'Resolved':
        return g.success;
      case 'In Progress':
        return g.warningFg;
      default:
        return g.danger;
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final finishDate = _status == 'Resolved'
          ? DateFormat('yyyy-MM-dd').format(DateTime.now())
          : null;
      await ApiService.updateComplaint(widget.complaint.id!, {
        'status': _status,
        'action':
            _actionCtrl.text.trim().isEmpty ? null : _actionCtrl.text.trim(),
        'feedback': _feedbackCtrl.text.trim().isEmpty
            ? null
            : _feedbackCtrl.text.trim(),
        'finish_date': finishDate,
      });
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onSaved();
      show3DSuccessDialog(
        context,
        title: 'Complaint Updated',
        subtitle:
            'House ${widget.complaint.houseno} issue is now marked "$_status".',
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
            Text(
              'Update Complaint',
              style: AppTheme.display(context, size: 19),
            ),
            const SizedBox(height: 2),
            Text(
              '${widget.complaint.houseno} · ${widget.complaint.title}',
              style: TextStyle(color: g.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                GrihaStatusBadge(
                  label: '${widget.complaint.priority} Priority',
                  color: g.primary,
                  background: g.primary.withValues(alpha: 0.12),
                ),
                if (widget.complaint.slaDueDate != null)
                  GrihaStatusBadge(
                    label: widget.complaint.slaBreached
                        ? 'SLA Breached (${widget.complaint.slaDueDate})'
                        : 'SLA: ${widget.complaint.slaDueDate}',
                    color: widget.complaint.slaBreached
                        ? g.danger
                        : g.textSecondary,
                    background: widget.complaint.slaBreached
                        ? g.dangerBg
                        : g.background,
                  ),
                if (widget.complaint.escalated)
                  GrihaStatusBadge(
                    label: 'ESCALATED',
                    color: g.warningFg,
                    background: g.warningBg,
                  ),
              ],
            ),
            if (widget.complaint.residentRating != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: g.warningBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Resident Rating: ${widget.complaint.residentRating}★'
                  '${(widget.complaint.residentReview ?? '').isNotEmpty ? ' · "${widget.complaint.residentReview}"' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: g.warningFg,
                  ),
                ),
              ),
            ],
            if (widget.complaint.photoUrl != null &&
                widget.complaint.photoUrl!.isNotEmpty) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  '${ApiService.baseUrl}${widget.complaint.photoUrl}',
                  height: 150,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              widget.readOnly
                  ? 'Resolution Status: ${widget.complaint.status}'
                  : 'Status',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: g.textPrimary,
              ),
            ),
            if (!widget.readOnly) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['Pending', 'In Progress', 'Resolved'].map((s) {
                  final sel = _status == s;
                  return ChoiceChip(
                    label: Text(s),
                    selected: sel,
                    onSelected: (_) => setState(() => _status = s),
                    selectedColor: _chipBg(g, s),
                    labelStyle: TextStyle(
                      color: sel ? _chipFg(g, s) : g.textSecondary,
                      fontWeight: sel ? FontWeight.w600 : FontWeight.normal,
                      fontSize: 12,
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _actionCtrl,
              readOnly: widget.readOnly,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Action Taken',
                hintText: 'What action was taken to resolve this?',
                prefixIcon: Icon(Icons.engineering_rounded, color: g.primary),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _feedbackCtrl,
              readOnly: widget.readOnly,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Feedback / Remarks',
                hintText: 'Any message for the resident...',
                prefixIcon: Icon(Icons.feedback_rounded, color: g.primary),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 22),
            if (widget.readOnly)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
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
