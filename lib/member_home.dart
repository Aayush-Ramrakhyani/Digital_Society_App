/*
 * member_home.dart
 *
 * Root scaffold for residents. Hosts four tabs (Notices, Complaints, Dues,
 * Profile) inside a floating frosted pill navigation bar with theme toggle,
 * unit pill badge, and smooth tab transitions.
 */

import 'package:flutter/material.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'notices_tab.dart';
import 'complaints_tab.dart';
import 'member_dues_tab.dart';
import 'gate_directory_tab.dart';
import 'community_hub_tab.dart';
import 'profile_tab.dart';
import 'add_complaint_page.dart';
import 'login_page.dart';
import 'sos_widgets.dart';
import 'widgets/griha_widgets.dart';

class MemberHome extends StatefulWidget {
  final MemberCredential member;
  const MemberHome({super.key, required this.member});

  @override
  State<MemberHome> createState() => _MemberHomeState();
}

class _MemberHomeState extends State<MemberHome> {
  int _idx = 0;
  bool _showPasswordBanner = false;
  final _complaintsKey = GlobalKey<ComplaintsTabState>();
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

  Future<void> _openAddComplaint() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddComplaintPage(houseno: widget.member.houseno),
      ),
    );
    if (added == true) {
      _complaintsKey.currentState?.load();
    }
  }

  void _goToDues() => setState(() => _idx = 2);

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
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
              ),
              child: Text(
                widget.member.houseno,
                style: AppTheme.tabular(
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
          ),
          const ThemeToggleButton(),
          IconButton(
            tooltip: 'Emergency SOS',
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () => showSosTriggerSheet(
              context,
              member: widget.member,
              onTriggered: () => _sosKey.currentState?.load(),
            ),
            icon: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: g.danger,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.sos_rounded,
                color: Colors.white,
                size: 18,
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
                NoticesTab(onOpenDues: _goToDues),
                ComplaintsTab(
                  key: _complaintsKey,
                  houseno: widget.member.houseno,
                ),
                MemberDuesTab(member: widget.member),
                GateDirectoryTab(member: widget.member),
                ProfileTab(member: widget.member, onOpenDues: _goToDues),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: _idx == 1
          ? FloatingActionButton.extended(
              onPressed: _openAddComplaint,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Report Issue'),
            )
          : null,
      bottomNavigationBar: FloatingGlassNavBar(
        selectedIndex: _idx,
        onDestinationSelected: (i) => setState(() => _idx = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.notifications_none_rounded),
            selectedIcon: Icon(Icons.notifications_rounded),
            label: 'Notices',
          ),
          NavigationDestination(
            icon: Icon(Icons.report_problem_outlined),
            selectedIcon: Icon(Icons.report_problem_rounded),
            label: 'Complaints',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Dues',
          ),
          NavigationDestination(
            icon: Icon(Icons.security_outlined),
            selectedIcon: Icon(Icons.security_rounded),
            label: 'Gate',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
