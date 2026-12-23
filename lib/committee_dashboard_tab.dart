/*
 * committee_dashboard_tab.dart
 *
 * Interactive committee overview featuring a 3D tilt greeting hero, quick
 * action pills, staggered 3D KPI tiles with count-up numbers and direct tab
 * navigation, a 3D extruded complaint resolution gauge using totalComplaints,
 * and clickable recent notices.
 */

import 'package:flutter/material.dart';
import 'api_service.dart';
import 'asset_tracker_page.dart';
import 'models.dart';
import 'sos_widgets.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class CommitteeDashboardTab extends StatefulWidget {
  final MemberCredential member;
  final void Function(String section, {String? complaintFilter})? onOpenSection;
  final VoidCallback? onQuickAddNotice;
  final VoidCallback? onQuickAddFamily;
  final VoidCallback? onSosUpdated;

  const CommitteeDashboardTab({
    super.key,
    required this.member,
    this.onOpenSection,
    this.onQuickAddNotice,
    this.onQuickAddFamily,
    this.onSosUpdated,
  });

  @override
  State<CommitteeDashboardTab> createState() => CommitteeDashboardTabState();
}

class CommitteeDashboardTabState extends State<CommitteeDashboardTab> {
  DashboardStats? _stats;
  List<Notice> _recentNotices = [];
  List<SocietyAsset> _attentionAssets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getStats(),
        ApiService.getNotices(),
        ApiService.getAssets(status: 'Attention')
            .catchError((_) => <SocietyAsset>[]),
      ]);
      if (mounted) {
        setState(() {
          _stats = results[0] as DashboardStats;
          _recentNotices = (results[1] as List<Notice>).take(3).toList();
          _attentionAssets = results[2] as List<SocietyAsset>;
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

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Morning';
    if (h < 17) return 'Afternoon';
    return 'Evening';
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
        children: [
          // 3D Tilt Greeting Hero
          Tilt3DCard(
            maxTilt: 0.10,
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: g.committeeCardColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: g.primary.withValues(alpha: 0.3),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Good $_greeting!',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.member.familyname,
                          style: AppTheme.display(
                            context,
                            size: 23,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: g.accent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            widget.member.roleDisplayTitle.toUpperCase(),
                            style: const TextStyle(
                              color: Color(0xFF1C1917),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.member.roleResponsibilitySummary,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 68,
                    height: 68,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: CustomPaint(
                      painter: IsometricBuildingPainter(
                        primaryColor: g.primaryDark,
                        accentColor: g.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Role-Tailored Quick Action Strip
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                if (widget.member.canManageNotices) ...[
                  _QuickActionPill(
                    icon: Icons.campaign_rounded,
                    label: 'Post Notice',
                    color: g.info,
                    onTap: widget.onQuickAddNotice ??
                        () => widget.onOpenSection?.call('notices'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (widget.member.canManageMembers) ...[
                  _QuickActionPill(
                    icon: Icons.person_add_rounded,
                    label: 'Add Family',
                    color: g.primary,
                    onTap: widget.onQuickAddFamily ??
                        () => widget.onOpenSection?.call('members'),
                  ),
                  const SizedBox(width: 8),
                ],
                _QuickActionPill(
                  icon: Icons.report_problem_rounded,
                  label: 'Pending Issues',
                  color: g.danger,
                  onTap: () => widget.onOpenSection
                      ?.call('complaints', complaintFilter: 'Pending'),
                ),
                const SizedBox(width: 8),
                _QuickActionPill(
                  icon: Icons.account_balance_wallet_rounded,
                  label: widget.member.canManageFinance
                      ? 'Dues & Penalties'
                      : 'Fee Ledger',
                  color: g.warningFg,
                  onTap: () => widget.onOpenSection?.call('fees'),
                ),
                const SizedBox(width: 8),
                _QuickActionPill(
                  icon: Icons.sos_rounded,
                  label: 'SOS Console',
                  color: g.danger,
                  onTap: () => showSosConsoleSheet(
                    context,
                    member: widget.member,
                    onUpdated: widget.onSosUpdated,
                  ),
                ),
                const SizedBox(width: 8),
                _QuickActionPill(
                  icon: Icons.security_rounded,
                  label: 'Gate & Staff',
                  color: g.success,
                  onTap: () => widget.onOpenSection?.call('gate'),
                ),
                const SizedBox(width: 8),
                _QuickActionPill(
                  icon: Icons.how_to_vote_rounded,
                  label: 'Hub & Vault',
                  color: g.primary,
                  onTap: () => widget.onOpenSection?.call('hub'),
                ),
                const SizedBox(width: 8),
                _QuickActionPill(
                  icon: Icons.build_circle_rounded,
                  label: 'Assets & AMC',
                  color: g.warningFg,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            AssetTrackerPage(member: widget.member),
                      ),
                    );
                    if (mounted) load();
                  },
                ),
                if (widget.member.canManageExecutiveAdmin) ...[
                  const SizedBox(width: 8),
                  _QuickActionPill(
                    icon: Icons.backup_rounded,
                    label: 'DB Backup',
                    color: g.info,
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        final b = await ApiService.createBackup();
                        if (!context.mounted) return;
                        final kb = ((b['size_bytes'] as num? ?? 0) / 1024)
                            .toStringAsFixed(1);
                        show3DSuccessDialog(
                          context,
                          title: 'Backup Created',
                          subtitle: '${b['filename']} ($kb KB)',
                        );
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(ApiService.friendlyError(e)),
                            backgroundColor: g.danger,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          if (_loading)
            const GrihaShimmerList(
              itemCount: 3,
              cardHeight: 110,
              shrinkWrap: true,
            )
          else if (_error != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: g.dangerBg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: g.danger.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud_off_rounded, color: g.danger),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(color: g.danger, fontSize: 13),
                    ),
                  ),
                  TextButton(onPressed: load, child: const Text('Retry')),
                ],
              ),
            )
          else if (_stats != null) ...[
            if (_attentionAssets.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: g.warningBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: g.warning.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.build_circle_rounded, color: g.warningFg),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_attentionAssets.length} Asset AMC / Service Due',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: g.warningFg,
                            ),
                          ),
                          Text(
                            _attentionAssets
                                .take(2)
                                .map((a) => '${a.name} (${a.amcStatus})')
                                .join(' · '),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: g.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                AssetTrackerPage(member: widget.member),
                          ),
                        );
                        if (mounted) load();
                      },
                      child: const Text('Review'),
                    ),
                  ],
                ),
              ),
            ],
            Text(
              'Society Overview',
              style: AppTheme.display(context, size: 17),
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.38,
              children: [
                Entrance3D(
                  index: 0,
                  child: _StatCard(
                    value: _stats!.totalMembers,
                    label: 'Total Families',
                    icon: Icons.people_rounded,
                    color: g.primary,
                    bg: g.primary.withValues(alpha: 0.12),
                    onTap: () => widget.onOpenSection?.call('members'),
                  ),
                ),
                Entrance3D(
                  index: 1,
                  child: _StatCard(
                    value: _stats!.pendingComplaints,
                    label: 'Pending Issues',
                    icon: Icons.report_problem_rounded,
                    color: g.danger,
                    bg: g.dangerBg,
                    onTap: () => widget.onOpenSection
                        ?.call('complaints', complaintFilter: 'Pending'),
                  ),
                ),
                Entrance3D(
                  index: 2,
                  child: _StatCard(
                    value: _stats!.totalNotices,
                    label: 'Notices Issued',
                    icon: Icons.campaign_rounded,
                    color: g.info,
                    bg: g.infoBg,
                    onTap: () => widget.onOpenSection?.call('notices'),
                  ),
                ),
                Entrance3D(
                  index: 3,
                  child: _StatCard(
                    value: _stats!.pendingMaintenance,
                    label: 'Pending Fees',
                    icon: Icons.account_balance_wallet_rounded,
                    color: g.warningFg,
                    bg: g.warningBg,
                    onTap: () => widget.onOpenSection?.call('fees'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 3D Complaint Resolution Gauge Card
            Entrance3D(
              index: 4,
              child: _ResolutionHealthCard(stats: _stats!),
            ),
            const SizedBox(height: 22),
          ],

          if (_recentNotices.isNotEmpty) ...[
            Row(
              children: [
                Text(
                  'Recent Notices',
                  style: AppTheme.display(context, size: 17),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => widget.onOpenSection?.call('notices'),
                  child: const Text('View all'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...List.generate(
              _recentNotices.length,
              (i) {
                final n = _recentNotices[i];
                return Entrance3D(
                  index: i + 5,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: g.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: g.surfaceBorder),
                      boxShadow: [
                        BoxShadow(
                          color: g.cardShadow,
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => showNoticeDetailSheet(context, n),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: g.infoBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(Icons.campaign_rounded,
                                  color: g.info, size: 18),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    n.head,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                      color: g.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${n.date} · ${n.issueBy}',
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
                            Icon(Icons.chevron_right_rounded,
                                size: 18, color: g.textSecondary),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Material(
      color: g.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: g.surfaceBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: g.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final int value;
  final String label;
  final IconData icon;
  final Color color;
  final Color bg;
  final VoidCallback? onTap;

  const _StatCard({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
    required this.bg,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Container(
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: g.surfaceBorder),
        boxShadow: [
          BoxShadow(
            color: g.cardShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 19),
                  ),
                  const Spacer(),
                  Icon(Icons.north_east_rounded,
                      size: 14, color: g.textSecondary.withValues(alpha: 0.7)),
                ],
              ),
              const Spacer(),
              TweenAnimationBuilder<int>(
                tween: IntTween(begin: 0, end: value),
                duration: const Duration(milliseconds: 700),
                builder: (_, v, __) => Text(
                  '$v',
                  style: AppTheme.tabular(
                    AppTheme.display(context, size: 28, color: color),
                  ),
                ),
              ),
              Text(
                label,
                style: TextStyle(fontSize: 11.5, color: g.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResolutionHealthCard extends StatelessWidget {
  final DashboardStats stats;
  const _ResolutionHealthCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final total = stats.totalComplaints;
    final resolvedOrActive =
        (total - stats.pendingComplaints).clamp(0, total);
    final ratio = total == 0 ? 1.0 : resolvedOrActive / total;
    final pct = (ratio * 100).round();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: g.surfaceBorder),
        boxShadow: [
          BoxShadow(
            color: g.cardShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Radial3DGauge(
            progress: ratio,
            centerValue: '$pct%',
            centerLabel: 'Addressed',
            color: g.success,
            size: 86,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Issue Resolution Health',
                  style: AppTheme.display(context, size: 15.5),
                ),
                const SizedBox(height: 6),
                Text(
                  total == 0
                      ? 'No complaints logged in the society yet.'
                      : '$resolvedOrActive of $total complaints are in progress or resolved.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: g.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    GrihaStatusBadge(
                      label: '$total Total',
                      color: g.info,
                      background: g.infoBg,
                    ),
                    GrihaStatusBadge(
                      label: '${stats.pendingComplaints} Pending',
                      color: g.danger,
                      background: g.dangerBg,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
