/*
 * staff_directory_view.dart
 *
 * Feature 1: Daily Domestic Help / Staff Attendance & Ratings.
 * Shared across GateDirectoryTab (Residents & Committee) and GuardHome (Guards):
 * - Guards & Committee can register domestic help, toggle Check-In / Check-Out,
 *   and inspect attendance logs.
 * - Residents can filter "My Unit", link/unlink staff to their flat, view
 *   live Inside/Away presence + attendance history, and submit 1–5 star reviews.
 */

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

const List<String> _kStaffRoles = [
  'Maid',
  'Cook',
  'Driver',
  'Nanny',
  'Gardener',
  'Car Wash',
];

class StaffDirectoryView extends StatefulWidget {
  final MemberCredential member;
  const StaffDirectoryView({super.key, required this.member});

  @override
  State<StaffDirectoryView> createState() => _StaffDirectoryViewState();
}

class _StaffDirectoryViewState extends State<StaffDirectoryView> {
  final _searchCtrl = TextEditingController();
  List<DailyStaff> _staff = [];
  bool _loading = true;
  String? _error;
  String _selectedRole = 'All';
  bool _mineOnly = false;
  bool _insideOnly = false;
  int? _busyStaffId;

  bool get _canGateCheck =>
      widget.member.isGuard || widget.member.isCommittee;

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
      final list = await ApiService.getStaff(
        role: _selectedRole == 'All' ? null : _selectedRole,
        mineOnly: _mineOnly,
      );
      if (!mounted) return;
      setState(() {
        _staff = list;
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

  List<DailyStaff> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _staff.where((s) {
      if (_insideOnly && !s.isInside) return false;
      if (q.isEmpty) return true;
      final inHouses = s.assignedHouses.any((h) => h.toLowerCase().contains(q));
      return s.name.toLowerCase().contains(q) ||
          s.roleType.toLowerCase().contains(q) ||
          s.badgeCode.toLowerCase().contains(q) ||
          s.phone.toLowerCase().contains(q) ||
          inHouses;
    }).toList();
  }

  IconData _roleIcon(String role) {
    switch (role) {
      case 'Cook':
        return Icons.restaurant_rounded;
      case 'Driver':
        return Icons.drive_eta_rounded;
      case 'Nanny':
        return Icons.child_friendly_rounded;
      case 'Gardener':
        return Icons.yard_rounded;
      case 'Car Wash':
        return Icons.local_car_wash_rounded;
      default:
        return Icons.cleaning_services_rounded;
    }
  }

  Future<void> _dial(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    await launchUrl(uri);
  }

  Future<void> _toggleGatePresence(DailyStaff s) async {
    setState(() => _busyStaffId = s.id);
    try {
      final updated = s.isInside
          ? await ApiService.checkoutStaff(s.id)
          : await ApiService.checkinStaff(s.id);
      if (!mounted) return;
      setState(() {
        _staff = [
          for (final item in _staff)
            if (item.id == updated.id) updated else item,
        ];
        _busyStaffId = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.isInside
                ? '${updated.name} checked IN at gate'
                : '${updated.name} checked OUT from gate',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyStaffId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiService.friendlyError(e))),
      );
    }
  }

  Future<void> _toggleMyUnit(DailyStaff s) async {
    final myHouse = widget.member.houseno.trim().toUpperCase();
    if (myHouse.isEmpty) return;
    final linked = s.assignedHouses.any((h) => h.toUpperCase() == myHouse);
    setState(() => _busyStaffId = s.id);
    try {
      if (linked) {
        await ApiService.unassignStaffHouse(s.id, myHouse);
      } else {
        await ApiService.assignStaffHouse(s.id, houseno: myHouse);
      }
      if (!mounted) return;
      setState(() => _busyStaffId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            linked
                ? 'Removed ${s.name} from Unit $myHouse'
                : 'Linked ${s.name} to Unit $myHouse',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyStaffId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiService.friendlyError(e))),
      );
    }
  }

  Future<void> _confirmDelete(DailyStaff s) async {
    final g = context.griha;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Staff Profile?'),
        content: Text(
          'Delete ${s.name} (${s.roleType}) and all attendance logs?',
        ),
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
      await ApiService.deleteStaff(s.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${s.name} removed')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiService.friendlyError(e))),
      );
    }
  }

  void _openAddStaffSheet() {
    final g = context.griha;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final housesCtrl = TextEditingController();
    String role = _kStaffRoles.first;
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
                  'Register Daily Help',
                  style: AppTheme.display(ctx, size: 19),
                ),
                Text(
                  'Issue a gate badge code for maids, cooks, drivers or nannies',
                  style: TextStyle(fontSize: 12.5, color: g.textSecondary),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: Icon(Icons.person_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: _kStaffRoles.map((r) {
                    return ChoiceChip(
                      label: Text(r),
                      selected: role == r,
                      onSelected: (_) => setModalState(() => role = r),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Phone Number',
                    prefixIcon: Icon(Icons.phone_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: housesCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Assigned Flats (optional)',
                    hintText: 'e.g. A101, B204',
                    prefixIcon: Icon(Icons.home_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().length < 2) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Staff name is required'),
                                ),
                              );
                              return;
                            }
                            setModalState(() => saving = true);
                            final houses = housesCtrl.text
                                .split(',')
                                .map((e) => e.trim().toUpperCase())
                                .where((e) => e.isNotEmpty)
                                .toList();
                            try {
                              await ApiService.addStaff({
                                'name': nameCtrl.text.trim(),
                                'role_type': role,
                                'phone': phoneCtrl.text.trim(),
                                'houses': houses,
                              });
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (!ctx.mounted) return;
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(ApiService.friendlyError(e)),
                                ),
                              );
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Save Staff Profile'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      housesCtrl.dispose();
    });
  }

  void _openReviewSheet(DailyStaff s) {
    final g = context.griha;
    int stars = s.myRating ?? 5;
    final commentCtrl = TextEditingController(text: s.myComment ?? '');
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
                  'Rate ${s.name}',
                  style: AppTheme.display(ctx, size: 19),
                ),
                Text(
                  '${s.roleType} · Badge ${s.badgeCode}',
                  style: TextStyle(fontSize: 12.5, color: g.textSecondary),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final score = i + 1;
                    final selected = score <= stars;
                    return IconButton(
                      iconSize: 36,
                      onPressed: () => setModalState(() => stars = score),
                      icon: Icon(
                        selected
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: selected ? g.warning : g.textSecondary,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: commentCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Feedback (punctuality, reliability...)',
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            setModalState(() => saving = true);
                            try {
                              final updated = await ApiService.rateStaff(
                                s.id,
                                rating: stars,
                                comment: commentCtrl.text,
                              );
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              if (!mounted) return;
                              setState(() {
                                _staff = [
                                  for (final item in _staff)
                                    if (item.id == updated.id) updated else item,
                                ];
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Saved $stars★ rating for ${s.name}'),
                                ),
                              );
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (!ctx.mounted) return;
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(ApiService.friendlyError(e)),
                                ),
                              );
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Submit Rating'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(commentCtrl.dispose);
  }

  void _openAttendanceSheet(DailyStaff s) {
    final g = context.griha;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.72,
        ),
        decoration: BoxDecoration(
          color: g.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: g.surfaceBorder),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
              'Attendance Log · ${s.name}',
              style: AppTheme.display(ctx, size: 18),
            ),
            Text(
              '${s.roleType} · Badge ${s.badgeCode}',
              style: TextStyle(fontSize: 12.5, color: g.textSecondary),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: FutureBuilder<List<StaffAttendanceRecord>>(
                future: ApiService.getStaffAttendance(s.id),
                builder: (ctx, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const GrihaShimmerList(itemCount: 3, cardHeight: 62);
                  }
                  if (snap.hasError) {
                    return GrihaErrorState(
                      message: ApiService.friendlyError(snap.error!),
                      onRetry: () => Navigator.pop(ctx),
                    );
                  }
                  final rows = snap.data ?? const <StaffAttendanceRecord>[];
                  if (rows.isEmpty) {
                    return const GrihaEmptyState(
                      icon: Icons.history_toggle_off_rounded,
                      title: 'No gate logs yet',
                      subtitle:
                          'Gate check-in and check-out entries will appear here.',
                    );
                  }
                  return ListView.separated(
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => Divider(color: g.divider),
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      final active = r.checkoutTime == null ||
                          r.checkoutTime!.trim().isEmpty;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: active ? g.successBg : g.background,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            active ? Icons.login_rounded : Icons.logout_rounded,
                            color: active ? g.success : g.textSecondary,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          'In: ${r.checkinTime}',
                          style: AppTheme.tabular(
                            TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: g.textPrimary,
                            ),
                          ),
                        ),
                        subtitle: Text(
                          '${active ? 'Currently inside' : 'Out: ${r.checkoutTime}'} · By ${r.loggedBy}',
                          style: TextStyle(
                            fontSize: 12,
                            color: g.textSecondary,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final items = _filtered;
    final insideCount = _staff.where((s) => s.isInside).length;
    final myHouse = widget.member.houseno.trim().toUpperCase();

    return Column(
      children: [
        GrihaSearchHeader(
          controller: _searchCtrl,
          hintText: 'Search maid, cook, driver, badge, or unit...',
          onChanged: (_) => setState(() {}),
          trailingAction: _canGateCheck
              ? Tooltip(
                  message: 'Register daily help',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _openAddStaffSheet,
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: g.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.person_add_alt_1_rounded,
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
              if (!widget.member.isGuard && myHouse.isNotEmpty) ...[
                FilterChip(
                  label: Text('My Unit ($myHouse)'),
                  selected: _mineOnly,
                  onSelected: (v) {
                    setState(() => _mineOnly = v);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
              ],
              FilterChip(
                label: Text('Inside ($insideCount)'),
                selected: _insideOnly,
                onSelected: (v) => setState(() => _insideOnly = v),
              ),
              const SizedBox(width: 8),
              for (final role in ['All', ..._kStaffRoles]) ...[
                ChoiceChip(
                  label: Text(role),
                  selected: _selectedRole == role,
                  onSelected: (_) {
                    if (_selectedRole == role) return;
                    setState(() => _selectedRole = role);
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
              ? const GrihaShimmerList(itemCount: 3, cardHeight: 120)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _error != null
                      ? GrihaErrorState(message: _error!, onRetry: _load)
                      : items.isEmpty
                          ? GrihaEmptyState(
                              icon: Icons.badge_outlined,
                              title: 'No daily help found',
                              subtitle: _canGateCheck
                                  ? 'Tap + to register maids, cooks, drivers, or nannies.'
                                  : 'No staff match the active filters.',
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 112),
                              itemCount: items.length,
                              itemBuilder: (_, i) {
                                final s = items[i];
                                final busy = _busyStaffId == s.id;
                                final linkedToMe = myHouse.isNotEmpty &&
                                    s.assignedHouses.any(
                                      (h) => h.toUpperCase() == myHouse,
                                    );
                                return Entrance3D(
                                  index: i,
                                  child: Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.all(10),
                                                decoration: BoxDecoration(
                                                  color: s.isInside
                                                      ? g.successBg
                                                      : g.accentSoft,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Icon(
                                                  _roleIcon(s.roleType),
                                                  color: s.isInside
                                                      ? g.success
                                                      : g.accent,
                                                  size: 20,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            s.name,
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              fontSize: 14.5,
                                                              color:
                                                                  g.textPrimary,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 6),
                                                        GrihaStatusBadge(
                                                          label: s.isInside
                                                              ? 'Inside'
                                                              : 'Away',
                                                          color: s.isInside
                                                              ? g.success
                                                              : g.textSecondary,
                                                          background: s.isInside
                                                              ? g.successBg
                                                              : g.background,
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      '${s.roleType} · Badge ${s.badgeCode}'
                                                      '${s.assignedHouses.isNotEmpty ? ' · Units ${s.assignedHouses.join(", ")}' : ''}',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: g.textSecondary,
                                                      ),
                                                    ),
                                                    if (s.lastCheckin != null ||
                                                        s.lastCheckout != null)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(top: 2),
                                                        child: Text(
                                                          s.isInside
                                                              ? 'In: ${s.lastCheckin}'
                                                              : 'Last Out: ${s.lastCheckout ?? s.lastCheckin}',
                                                          style:
                                                              AppTheme.tabular(
                                                            TextStyle(
                                                              fontSize: 11.5,
                                                              color: g
                                                                  .textSecondary,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: g.warningBg,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.star_rounded,
                                                      size: 15,
                                                      color: g.warning,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      s.reviewCount > 0
                                                          ? '${s.avgRating.toStringAsFixed(1)} (${s.reviewCount})'
                                                          : 'Unrated',
                                                      style: AppTheme.tabular(
                                                        TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: g.warningFg,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (s.phone.isNotEmpty)
                                                OutlinedButton.icon(
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                  onPressed: () =>
                                                      _dial(s.phone),
                                                  icon: const Icon(
                                                    Icons.call_rounded,
                                                    size: 15,
                                                  ),
                                                  label: const Text('Call'),
                                                ),
                                              OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                ),
                                                onPressed: () =>
                                                    _openAttendanceSheet(s),
                                                icon: const Icon(
                                                  Icons.history_rounded,
                                                  size: 15,
                                                ),
                                                label: const Text('Logs'),
                                              ),
                                              if (!widget.member.isGuard &&
                                                  myHouse.isNotEmpty)
                                                OutlinedButton.icon(
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    foregroundColor: linkedToMe
                                                        ? g.primary
                                                        : g.textSecondary,
                                                  ),
                                                  onPressed: busy
                                                      ? null
                                                      : () => _toggleMyUnit(s),
                                                  icon: Icon(
                                                    linkedToMe
                                                        ? Icons
                                                            .check_circle_rounded
                                                        : Icons
                                                            .add_home_rounded,
                                                    size: 15,
                                                  ),
                                                  label: Text(
                                                    linkedToMe
                                                        ? 'My Unit'
                                                        : 'Assign',
                                                  ),
                                                ),
                                              if (!widget.member.isGuard)
                                                OutlinedButton.icon(
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                  onPressed: () =>
                                                      _openReviewSheet(s),
                                                  icon: const Icon(
                                                    Icons.rate_review_outlined,
                                                    size: 15,
                                                  ),
                                                  label: Text(
                                                    s.myRating != null
                                                        ? '${s.myRating}★'
                                                        : 'Rate',
                                                  ),
                                                ),
                                              if (_canGateCheck)
                                                FilledButton.icon(
                                                  style: FilledButton.styleFrom(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    backgroundColor: s.isInside
                                                        ? g.accent
                                                        : g.primary,
                                                  ),
                                                  onPressed: busy
                                                      ? null
                                                      : () =>
                                                          _toggleGatePresence(
                                                              s),
                                                  icon: Icon(
                                                    s.isInside
                                                        ? Icons.logout_rounded
                                                        : Icons.login_rounded,
                                                    size: 15,
                                                  ),
                                                  label: Text(
                                                    s.isInside
                                                        ? 'Check Out'
                                                        : 'Check In',
                                                  ),
                                                ),
                                              if (widget.member.isCommittee)
                                                IconButton(
                                                  tooltip: 'Remove staff',
                                                  icon: Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    color: g.danger,
                                                    size: 19,
                                                  ),
                                                  onPressed: () =>
                                                      _confirmDelete(s),
                                                ),
                                            ],
                                          ),
                                        ],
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
