/*
 * committee_home.dart
 *
 * Role-specific Committee root scaffold supporting five Managing Committee
 * roles (Chairman, Secretary, Treasurer, Joint Secretary, Facility Head).
 * Tailors bottom navigation tabs, badge labels, and navigation shortcuts to
 * each role's responsibilities and backend permissions.
 */

import 'package:flutter/material.dart';
import 'api_service.dart';
import 'asset_tracker_page.dart';
import 'models.dart';
import 'sos_widgets.dart';
import 'theme.dart';
import 'committee_dashboard_tab.dart';
import 'committee_members_tab.dart';
import 'committee_complaints_tab.dart';
import 'committee_notices_tab.dart';
import 'committee_maintenance_tab.dart';
import 'document_vault_view.dart';
import 'gate_directory_tab.dart';
import 'community_hub_tab.dart';
import 'add_member_page.dart';
import 'add_notice_page.dart';
import 'login_page.dart';
import 'widgets/griha_widgets.dart';

class _CommitteeTabSpec {
  final String id;
  final Widget widget;
  final NavigationDestination destination;

  const _CommitteeTabSpec({
    required this.id,
    required this.widget,
    required this.destination,
  });
}

class CommitteeHome extends StatefulWidget {
  final MemberCredential member;
  const CommitteeHome({super.key, required this.member});

  @override
  State<CommitteeHome> createState() => _CommitteeHomeState();
}

class _CommitteeHomeState extends State<CommitteeHome> {
  int _idx = 0;
  bool _showPasswordBanner = false;
  final _dashboardKey = GlobalKey<CommitteeDashboardTabState>();
  final _membersKey = GlobalKey<CommitteeMembersTabState>();
  final _complaintsKey = GlobalKey<CommitteeComplaintsTabState>();
  final _noticesKey = GlobalKey<CommitteeNoticesTabState>();
  final _sosKey = GlobalKey<SosLiveBannerState>();

  @override
  void initState() {
    super.initState();
    _showPasswordBanner = widget.member.mustChangePassword;
  }

  void _logout() {
    ApiService.logout();
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const LoginPage(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
      (_) => false,
    );
  }

  List<_CommitteeTabSpec> _buildTabs() {
    final m = widget.member;
    final dashboardSpec = _CommitteeTabSpec(
      id: 'dashboard',
      widget: CommitteeDashboardTab(
        key: _dashboardKey,
        member: m,
        onOpenSection: _openSection,
        onQuickAddNotice: _quickAddNotice,
        onQuickAddFamily: _quickAddFamily,
        onSosUpdated: () => _sosKey.currentState?.load(),
      ),
      destination: const NavigationDestination(
        icon: Icon(Icons.dashboard_outlined),
        selectedIcon: Icon(Icons.dashboard_rounded),
        label: 'Dashboard',
      ),
    );
    final membersSpec = _CommitteeTabSpec(
      id: 'members',
      widget: CommitteeMembersTab(key: _membersKey, member: m),
      destination: const NavigationDestination(
        icon: Icon(Icons.people_outline_rounded),
        selectedIcon: Icon(Icons.people_rounded),
        label: 'Members',
      ),
    );
    final complaintsSpec = _CommitteeTabSpec(
      id: 'complaints',
      widget: CommitteeComplaintsTab(key: _complaintsKey, member: m),
      destination: const NavigationDestination(
        icon: Icon(Icons.report_problem_outlined),
        selectedIcon: Icon(Icons.report_problem_rounded),
        label: 'Complaints',
      ),
    );
    final noticesSpec = _CommitteeTabSpec(
      id: 'notices',
      widget: CommitteeNoticesTab(key: _noticesKey, member: m),
      destination: const NavigationDestination(
        icon: Icon(Icons.campaign_outlined),
        selectedIcon: Icon(Icons.campaign_rounded),
        label: 'Notices',
      ),
    );
    final feesSpec = _CommitteeTabSpec(
      id: 'fees',
      widget: CommitteeMaintenanceTab(member: m),
      destination: const NavigationDestination(
        icon: Icon(Icons.account_balance_wallet_outlined),
        selectedIcon: Icon(Icons.account_balance_wallet_rounded),
        label: 'Fees',
      ),
    );

    if (m.isTreasurer) {
      return [
        dashboardSpec,
        feesSpec,
        _CommitteeTabSpec(
          id: 'assets',
          widget: AssetTrackerView(member: m, showEmbeddedAddButton: true),
          destination: const NavigationDestination(
            icon: Icon(Icons.build_circle_outlined),
            selectedIcon: Icon(Icons.build_circle_rounded),
            label: 'Assets',
          ),
        ),
        _CommitteeTabSpec(
          id: 'docs',
          widget: DocumentVaultView(member: m),
          destination: const NavigationDestination(
            icon: Icon(Icons.folder_copy_outlined),
            selectedIcon: Icon(Icons.folder_copy_rounded),
            label: 'Audit Docs',
          ),
        ),
        noticesSpec,
      ];
    }

    if (m.isFacility) {
      return [
        dashboardSpec,
        complaintsSpec,
        _CommitteeTabSpec(
          id: 'assets',
          widget: AssetTrackerView(member: m, showEmbeddedAddButton: true),
          destination: const NavigationDestination(
            icon: Icon(Icons.build_circle_outlined),
            selectedIcon: Icon(Icons.build_circle_rounded),
            label: 'Assets',
          ),
        ),
        _CommitteeTabSpec(
          id: 'gate',
          widget: GateDirectoryTab(member: m),
          destination: const NavigationDestination(
            icon: Icon(Icons.security_outlined),
            selectedIcon: Icon(Icons.security_rounded),
            label: 'Gate & Staff',
          ),
        ),
        noticesSpec,
      ];
    }

    if (m.isJointSecretary) {
      return [
        dashboardSpec,
        complaintsSpec,
        noticesSpec,
        _CommitteeTabSpec(
          id: 'hub',
          widget: CommunityHubBody(member: m, initialSection: 2),
          destination: const NavigationDestination(
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum_rounded),
            label: 'Hub & Docs',
          ),
        ),
        membersSpec,
      ];
    }

    if (m.isSecretary) {
      return [
        dashboardSpec,
        membersSpec,
        complaintsSpec,
        noticesSpec,
        _CommitteeTabSpec(
          id: 'hub',
          widget: CommunityHubBody(member: m, initialSection: 2),
          destination: const NavigationDestination(
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum_rounded),
            label: 'Hub & Docs',
          ),
        ),
      ];
    }

    // Chairman: Full Society Oversight across all 5 primary pillars
    return [
      dashboardSpec,
      membersSpec,
      complaintsSpec,
      noticesSpec,
      feesSpec,
    ];
  }

  void _openSection(String section, {String? complaintFilter}) {
    final tabs = _buildTabs();
    final foundIdx = tabs.indexWhere((t) => t.id == section);
    if (foundIdx != -1) {
      setState(() => _idx = foundIdx);
      if (section == 'complaints' && complaintFilter != null) {
        _complaintsKey.currentState?.setStatusFilter(complaintFilter);
      }
      return;
    }

    if (section == 'gate') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GateDirectoryPage(member: widget.member),
        ),
      );
    } else if (section == 'hub') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CommunityHubPage(member: widget.member),
        ),
      );
    } else if (section == 'assets') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AssetTrackerPage(member: widget.member),
        ),
      );
    } else if (section == 'fees') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: const Text('Society Fee Ledger'),
              flexibleSpace: Container(decoration: context.griha.headerDecoration),
            ),
            body: CommitteeMaintenanceTab(member: widget.member),
          ),
        ),
      );
    } else if (section == 'complaints') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: const Text('Society Complaints'),
              flexibleSpace: Container(decoration: context.griha.headerDecoration),
            ),
            body: CommitteeComplaintsTab(member: widget.member),
          ),
        ),
      );
    } else if (section == 'members') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: const Text('Member Directory'),
              flexibleSpace: Container(decoration: context.griha.headerDecoration),
            ),
            body: CommitteeMembersTab(member: widget.member),
          ),
        ),
      );
    }
  }

  Future<void> _quickAddNotice() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddNoticePage(issuedBy: widget.member.familyname),
      ),
    );
    if (added == true) {
      _noticesKey.currentState?.load();
      _dashboardKey.currentState?.load();
    }
  }

  Future<void> _quickAddFamily() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddMemberPage(currentUser: widget.member),
      ),
    );
    if (added == true) {
      _membersKey.currentState?.load();
      _dashboardKey.currentState?.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final tabs = _buildTabs();
    final safeIdx = _idx >= tabs.length ? 0 : _idx;

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        flexibleSpace: Container(decoration: g.headerDecoration),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.apartment_rounded, color: Colors.white, size: 22),
            SizedBox(width: 8),
            Text('Griha'),
          ],
        ),
        actions: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: g.accent.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                widget.member.roleShortBadge,
                style: const TextStyle(
                  color: Color(0xFF1C1917),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.how_to_vote_rounded, color: Colors.white),
            tooltip: 'Polls, Amenities & Docs',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CommunityHubPage(member: widget.member),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.security_rounded, color: Colors.white),
            tooltip: 'Gate, Vehicles & SOS',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => GateDirectoryPage(member: widget.member),
                ),
              );
            },
          ),
          const ThemeToggleButton(),
          IconButton(
            icon: const Icon(Icons.key_rounded, color: Colors.white),
            tooltip: 'Change Password',
            onPressed: () async {
              final changed = await showChangePasswordSheet(context);
              if (changed == true && mounted) {
                setState(() => _showPasswordBanner = false);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: Colors.white),
            tooltip: 'Logout',
            onPressed: _logout,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_showPasswordBanner)
            MustChangePasswordBanner(
              onChangeNow: () async {
                final changed = await showChangePasswordSheet(context);
                if (changed == true && mounted) {
                  setState(() => _showPasswordBanner = false);
                }
              },
              onDismiss: () => setState(() => _showPasswordBanner = false),
            ),
          SosLiveBanner(key: _sosKey, member: widget.member),
          Expanded(
            child: IndexedStack(
              index: safeIdx,
              children: tabs.map((t) => t.widget).toList(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: FloatingGlassNavBar(
        selectedIndex: safeIdx,
        onDestinationSelected: (i) => setState(() => _idx = i),
        destinations: tabs.map((t) => t.destination).toList(),
      ),
    );
  }
}
