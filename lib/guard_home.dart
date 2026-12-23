/*
 * guard_home.dart
 *
 * Dedicated Gatekeeper console for security guard accounts (role == 'guard').
 * Features 4 tabs in FloatingGlassNavBar:
 *   1. Gate Desk: OTP guest pass verification, walk-in visitor logging, and
 *      1-tap visitor check-out.
 *   2. Daily Help: Register maids/cooks/drivers and toggle gate Check-In / Out.
 *   3. Vehicles: Live plate/unit/slot lookup across the society.
 *   4. Contacts: Emergency SOS & vendor helplines with 1-tap dialing.
 */

import 'package:flutter/material.dart';
import 'api_service.dart';
import 'gate_directory_tab.dart';
import 'login_page.dart';
import 'models.dart';
import 'sos_widgets.dart';
import 'staff_directory_view.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class GuardHome extends StatefulWidget {
  final MemberCredential member;
  const GuardHome({super.key, required this.member});

  @override
  State<GuardHome> createState() => _GuardHomeState();
}

class _GuardHomeState extends State<GuardHome> {
  int _idx = 0;
  bool _showPasswordBanner = false;
  final _deskKey = GlobalKey<_GateDeskTabState>();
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
            Icon(Icons.security_rounded, color: Colors.white, size: 22),
            SizedBox(width: 8),
            Text('Griha Gate'),
          ],
        ),
        actions: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: g.accent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'GUARD',
                style: TextStyle(
                  color: Color(0xFF1C1917),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          const ThemeToggleButton(),
          IconButton(
            icon: const Icon(Icons.crisis_alert_rounded, color: Colors.white),
            tooltip: 'SOS Incident Console',
            onPressed: () => showSosConsoleSheet(
              context,
              member: widget.member,
              onUpdated: () => _sosKey.currentState?.load(),
            ),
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
                _GateDeskTab(key: _deskKey),
                StaffDirectoryView(member: widget.member),
                VehicleRegistryView(
                  member: widget.member,
                  allowRegister: false,
                ),
                ContactsDirectoryView(
                  isCommittee: false,
                  member: widget.member,
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: _idx == 0
          ? FloatingActionButton.extended(
              onPressed: () => _deskKey.currentState?.openWalkInSheet(),
              icon: const Icon(Icons.person_add_rounded),
              label: const Text('Log Visitor'),
            )
          : null,
      bottomNavigationBar: FloatingGlassNavBar(
        selectedIndex: _idx,
        onDestinationSelected: (i) => setState(() => _idx = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.door_front_door_outlined),
            selectedIcon: Icon(Icons.door_front_door_rounded),
            label: 'Gate Desk',
          ),
          NavigationDestination(
            icon: Icon(Icons.cleaning_services_outlined),
            selectedIcon: Icon(Icons.cleaning_services_rounded),
            label: 'Daily Help',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car_rounded),
            label: 'Vehicles',
          ),
          NavigationDestination(
            icon: Icon(Icons.sos_outlined),
            selectedIcon: Icon(Icons.sos_rounded),
            label: 'Contacts',
          ),
        ],
      ),
    );
  }
}

class _GateDeskTab extends StatefulWidget {
  const _GateDeskTab({super.key});

  @override
  State<_GateDeskTab> createState() => _GateDeskTabState();
}

class _GateDeskTabState extends State<_GateDeskTab> {
  final _otpCtrl = TextEditingController();
  List<VisitorLog> _visitors = [];
  List<UnitSummary> _units = [];
  bool _loading = true;
  bool _verifying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getVisitors(),
        ApiService.getUnits().catchError((_) => <UnitSummary>[]),
      ]);
      if (mounted) {
        setState(() {
          _visitors = results[0] as List<VisitorLog>;
          _units = results[1] as List<UnitSummary>;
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

  Future<void> _verifyOtp() async {
    final code = _otpCtrl.text.trim();
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the 6-digit guest OTP')),
      );
      return;
    }
    setState(() => _verifying = true);
    try {
      final v = await ApiService.verifyGuestPass(code);
      _otpCtrl.clear();
      if (!mounted) return;
      setState(() => _verifying = false);
      await _load();
      if (mounted) {
        show3DSuccessDialog(
          context,
          title: 'Guest Checked In',
          subtitle: '${v.visitorName} cleared for Unit ${v.houseno}.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _verifying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiService.friendlyError(e)),
          backgroundColor: context.griha.danger,
        ),
      );
    }
  }

  Future<void> _checkout(VisitorLog v) async {
    if (v.id == null) return;
    try {
      await ApiService.checkoutVisitor(v.id!);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ApiService.friendlyError(e)),
            backgroundColor: context.griha.danger,
          ),
        );
      }
    }
  }

  void openWalkInSheet() {
    final g = context.griha;
    final houseCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final vehCtrl = TextEditingController();
    String purpose = 'Delivery';
    bool saving = false;

    showModalBottomSheet(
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
                Text('Log Walk-In Entry',
                    style: AppTheme.display(ctx, size: 19)),
                const SizedBox(height: 14),
                Autocomplete<UnitSummary>(
                  optionsBuilder: (val) {
                    if (val.text.isEmpty) return const Iterable.empty();
                    final q = val.text.toLowerCase();
                    return _units.where(
                      (u) =>
                          u.houseno.toLowerCase().contains(q) ||
                          u.familyname.toLowerCase().contains(q),
                    );
                  },
                  displayStringForOption: (u) => '${u.houseno} – ${u.familyname}',
                  onSelected: (u) => houseCtrl.text = u.houseno,
                  fieldViewBuilder: (_, ctrl, focus, __) => TextField(
                    controller: ctrl,
                    focusNode: focus,
                    textCapitalization: TextCapitalization.characters,
                    onChanged: (v) => houseCtrl.text = v,
                    decoration: InputDecoration(
                      labelText: 'Visiting Unit / House No',
                      prefixIcon: Icon(Icons.home_rounded, color: g.primary),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Visitor / Courier Name',
                    prefixIcon: Icon(Icons.person_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: ['Delivery', 'Guest', 'Cab', 'Service'].map((p) {
                    return ChoiceChip(
                      label: Text(p),
                      selected: purpose == p,
                      onSelected: (_) => setModalState(() => purpose = p),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Phone',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: vehCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Vehicle No',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (houseCtrl.text.trim().isEmpty ||
                                nameCtrl.text.trim().isEmpty) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content:
                                      Text('House number and name are required'),
                                ),
                              );
                              return;
                            }
                            setModalState(() => saving = true);
                            try {
                              await ApiService.logVisitor({
                                'houseno': houseCtrl.text.trim().toUpperCase(),
                                'visitor_name': nameCtrl.text.trim(),
                                'phone': phoneCtrl.text.trim(),
                                'purpose': purpose,
                                'vehicle_no': vehCtrl.text.trim(),
                              });
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(ApiService.friendlyError(e)),
                                    backgroundColor: g.danger,
                                  ),
                                );
                              }
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Check In Visitor'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      houseCtrl.dispose();
      nameCtrl.dispose();
      phoneCtrl.dispose();
      vehCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return RefreshIndicator(
      onRefresh: _load,
      child: _loading
          ? const GrihaShimmerList(itemCount: 4, cardHeight: 96)
          : _error != null
              ? GrihaErrorState(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
                  children: [
                    // OTP Guest Pass Verification Box
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: g.committeeCardColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'VERIFY GUEST OTP',
                            style: TextStyle(
                              color: g.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _otpCtrl,
                                  keyboardType: TextInputType.number,
                                  style: AppTheme.tabular(
                                    TextStyle(
                                      color: g.textPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  decoration: const InputDecoration(
                                    hintText: '6-digit code',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              ElevatedButton(
                                onPressed: _verifying ? null : _verifyOtp,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: g.accent,
                                  foregroundColor: const Color(0xFF1C1917),
                                ),
                                child: _verifying
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Text('Verify'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Recent Gate Activity',
                      style: AppTheme.display(context, size: 17),
                    ),
                    const SizedBox(height: 10),
                    if (_visitors.isEmpty)
                      const SizedBox(
                        height: 220,
                        child: GrihaEmptyState(
                          icon: Icons.door_front_door_outlined,
                          title: 'No gate logs yet',
                          subtitle:
                              'Tap Log Visitor below to record an entry.',
                        ),
                      )
                    else
                      ...List.generate(_visitors.length, (i) {
                        final v = _visitors[i];
                        final isInside = v.status == 'Inside';
                        final isExpected = v.status == 'Expected';
                        final color = isInside
                            ? g.success
                            : isExpected
                                ? g.info
                                : g.textSecondary;
                        final bg = isInside
                            ? g.successBg
                            : isExpected
                                ? g.infoBg
                                : g.background;

                        return Entrance3D(
                          index: i,
                          child: Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: bg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      isInside
                                          ? Icons.login_rounded
                                          : isExpected
                                              ? Icons.vpn_key_rounded
                                              : Icons.logout_rounded,
                                      color: color,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${v.visitorName} · ${v.purpose}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                            color: g.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          'Unit ${v.houseno}${v.entryTime != null ? ' · In: ${v.entryTime}' : ''}${v.exitTime != null ? ' · Out: ${v.exitTime}' : ''}',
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
                                  if (isInside)
                                    OutlinedButton(
                                      onPressed: () => _checkout(v),
                                      child: const Text('Check Out',
                                          style: TextStyle(fontSize: 12)),
                                    )
                                  else
                                    GrihaStatusBadge(
                                      label: v.status,
                                      color: color,
                                      background: bg,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
    );
  }
}
