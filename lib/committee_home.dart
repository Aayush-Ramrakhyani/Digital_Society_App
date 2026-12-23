/*
 * committee_home.dart
 *
 * Root scaffold for committee members (chairman, secretary, treasurer).
 * Hosts five tabs inside a FloatingGlassNavBar with theme toggle, role badge,
 * and cross-tab navigation callbacks for Dashboard KPI tiles and quick actions.
 */

import 'package:flutter/material.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'committee_dashboard_tab.dart';
import 'committee_members_tab.dart';
import 'committee_complaints_tab.dart';
import 'committee_notices_tab.dart';
import 'committee_maintenance_tab.dart';
import 'gate_directory_tab.dart';
import 'community_hub_tab.dart';
import 'add_member_page.dart';
import 'add_notice_page.dart';
import 'login_page.dart';
import 'sos_widgets.dart';
import 'widgets/griha_widgets.dart';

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

  void _switchTab(int index, {String? complaintFilter}) {
    setState(() => _idx = index);
    if (index == 2 && complaintFilter != null) {
      _complaintsKey.currentState?.setStatusFilter(complaintFilter);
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
      MaterialPageRoute(builder: (_) => const AddMemberPage()),
    );
    if (added == true) {
      _membersKey.currentState?.load();
      _dashboardKey.currentState?.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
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
                widget.member.role.toUpperCase(),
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
              index: _idx,
              children: [
                CommitteeDashboardTab(
                  key: _dashboardKey,
                  member: widget.member,
                  onNavigateTab: _switchTab,
                  onQuickAddNotice: _quickAddNotice,
                  onQuickAddFamily: _quickAddFamily,
                  onSosUpdated: () => _sosKey.currentState?.load(),
                ),
                CommitteeMembersTab(key: _membersKey),
                CommitteeComplaintsTab(key: _complaintsKey),
                CommitteeNoticesTab(key: _noticesKey, member: widget.member),
                const CommitteeMaintenanceTab(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: FloatingGlassNavBar(
        selectedIndex: _idx,
        onDestinationSelected: (i) => setState(() => _idx = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Members',
          ),
          NavigationDestination(
            icon: Icon(Icons.report_problem_outlined),
            selectedIcon: Icon(Icons.report_problem_rounded),
            label: 'Complaints',
          ),
          NavigationDestination(
            icon: Icon(Icons.campaign_outlined),
            selectedIcon: Icon(Icons.campaign_rounded),
            label: 'Notices',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Fees',
          ),
        ],
      ),
    );
  }
}
