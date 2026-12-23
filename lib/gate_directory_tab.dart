/*
 * gate_directory_tab.dart
 *
 * Shared Gate, Vehicles & Emergency Directory module used by Residents (inside
 * MemberHome) and Committee (via GateDirectoryPage). Also exports reusable
 * VehicleRegistryView and ContactsDirectoryView for GuardHome.
 */

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_service.dart';
import 'models.dart';
import 'sos_widgets.dart';
import 'staff_directory_view.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class GateDirectoryPage extends StatelessWidget {
  final MemberCredential member;
  const GateDirectoryPage({super.key, required this.member});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gate, Vehicles & SOS'),
        flexibleSpace: Container(decoration: g.headerDecoration),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: const [ThemeToggleButton()],
      ),
      body: GateDirectoryTab(member: member),
    );
  }
}

class GateDirectoryTab extends StatefulWidget {
  final MemberCredential member;
  const GateDirectoryTab({super.key, required this.member});

  @override
  State<GateDirectoryTab> createState() => _GateDirectoryTabState();
}

class _GateDirectoryTabState extends State<GateDirectoryTab> {
  int _segment = 0; // 0 = Visitors, 1 = Daily Help, 2 = Vehicles, 3 = SOS

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Column(
      children: [
        Container(
          color: g.surface,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: 0,
                  label: Text('Visitors', style: TextStyle(fontSize: 11.5)),
                  icon: Icon(Icons.badge_rounded, size: 15),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text('Help', style: TextStyle(fontSize: 11.5)),
                  icon: Icon(Icons.cleaning_services_rounded, size: 15),
                ),
                ButtonSegment(
                  value: 2,
                  label: Text('Vehicles', style: TextStyle(fontSize: 11.5)),
                  icon: Icon(Icons.directions_car_rounded, size: 15),
                ),
                ButtonSegment(
                  value: 3,
                  label: Text('SOS', style: TextStyle(fontSize: 11.5)),
                  icon: Icon(Icons.sos_rounded, size: 15),
                ),
              ],
              selected: {_segment},
              onSelectionChanged: (s) => setState(() => _segment = s.first),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _segment,
            children: [
              _VisitorPassesView(member: widget.member),
              StaffDirectoryView(member: widget.member),
              VehicleRegistryView(member: widget.member),
              ContactsDirectoryView(
                isCommittee: widget.member.canManageContacts,
                member: widget.member,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Visitors & Guest Pass Invites ────────────────────────────────────────────

class _VisitorPassesView extends StatefulWidget {
  final MemberCredential member;
  const _VisitorPassesView({required this.member});

  @override
  State<_VisitorPassesView> createState() => _VisitorPassesViewState();
}

class _VisitorPassesViewState extends State<_VisitorPassesView> {
  List<VisitorLog> _visitors = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.getVisitors();
      if (mounted) {
        setState(() {
          _visitors = data;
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

  void _openInviteSheet() {
    final g = context.griha;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final vehCtrl = TextEditingController();
    final houseCtrl = TextEditingController(
      text: widget.member.isCommittee ? '' : widget.member.houseno,
    );
    String purpose = 'Guest';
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
                Text('Create Guest Pass', style: AppTheme.display(ctx, size: 19)),
                Text(
                  'Generate a 6-digit OTP for security gate verification',
                  style: TextStyle(fontSize: 12.5, color: g.textSecondary),
                ),
                const SizedBox(height: 16),
                if (widget.member.isCommittee) ...[
                  TextField(
                    controller: houseCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'House Number',
                      hintText: 'e.g. A101',
                      prefixIcon: Icon(Icons.home_rounded, color: g.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Guest / Delivery Name',
                    prefixIcon: Icon(Icons.person_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: ['Guest', 'Delivery', 'Cab', 'Service'].map((p) {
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
                          labelText: 'Phone (optional)',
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
                  child: ElevatedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().isEmpty ||
                                (widget.member.isCommittee &&
                                    houseCtrl.text.trim().isEmpty)) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter required details'),
                                ),
                              );
                              return;
                            }
                            setModalState(() => saving = true);
                            try {
                              final created = await ApiService.inviteGuest({
                                if (widget.member.isCommittee)
                                  'houseno': houseCtrl.text.trim().toUpperCase(),
                                'visitor_name': nameCtrl.text.trim(),
                                'phone': phoneCtrl.text.trim(),
                                'purpose': purpose,
                                'vehicle_no': vehCtrl.text.trim(),
                              });
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                              if (mounted) {
                                show3DSuccessDialog(
                                  context,
                                  title: 'Pass Code: ${created.passCode}',
                                  subtitle:
                                      'Share this 6-digit OTP with ${created.visitorName} for main gate entry.',
                                );
                              }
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
                    icon: const Icon(Icons.qr_code_2_rounded),
                    label: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Generate OTP Pass'),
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
      vehCtrl.dispose();
      houseCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return RefreshIndicator(
      onRefresh: _load,
      child: _loading
          ? const GrihaShimmerList(itemCount: 3, cardHeight: 96)
          : _error != null
              ? GrihaErrorState(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
                  children: [
                    ElevatedButton.icon(
                      onPressed: _openInviteSheet,
                      icon: const Icon(Icons.add_moderator_rounded),
                      label: const Text('Invite Guest / Pre-Approve OTP'),
                    ),
                    const SizedBox(height: 14),
                    if (_visitors.isEmpty)
                      const SizedBox(
                        height: 240,
                        child: GrihaEmptyState(
                          icon: Icons.badge_outlined,
                          title: 'No visitor activity yet',
                          subtitle:
                              'Pre-approved guest passes and gate check-ins will appear here.',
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
                                      isExpected
                                          ? Icons.vpn_key_rounded
                                          : isInside
                                              ? Icons.login_rounded
                                              : Icons.logout_rounded,
                                      color: color,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${v.visitorName} (${v.purpose})',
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
                                        if (isExpected && v.passCode.isNotEmpty)
                                          GestureDetector(
                                            onTap: () {
                                              Clipboard.setData(
                                                ClipboardData(text: v.passCode),
                                              );
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'Copied OTP ${v.passCode}',
                                                  ),
                                                ),
                                              );
                                            },
                                            child: Text(
                                              'Gate OTP: ${v.passCode} (tap to copy)',
                                              style: AppTheme.tabular(
                                                TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: g.primary,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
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

// ── Shared Vehicle & Parking Registry View ───────────────────────────────────

class VehicleRegistryView extends StatefulWidget {
  final MemberCredential member;
  final bool allowRegister;

  const VehicleRegistryView({
    super.key,
    required this.member,
    this.allowRegister = true,
  });

  @override
  State<VehicleRegistryView> createState() => _VehicleRegistryViewState();
}

class _VehicleRegistryViewState extends State<VehicleRegistryView> {
  final _searchCtrl = TextEditingController();
  List<VehicleRecord> _vehicles = [];
  bool _loading = true;
  String? _error;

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

  Future<void> _load([String? q]) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data =
          await ApiService.getVehicles(query: q ?? _searchCtrl.text);
      if (mounted) {
        setState(() {
          _vehicles = data;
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

  Future<void> _deleteVehicle(VehicleRecord v) async {
    if (v.id == null) return;
    try {
      await ApiService.deleteVehicle(v.id!);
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

  void _openRegisterSheet() {
    final g = context.griha;
    final plateCtrl = TextEditingController();
    final modelCtrl = TextEditingController();
    final slotCtrl = TextEditingController();
    final houseCtrl = TextEditingController(
      text: widget.member.isCommittee ? '' : widget.member.houseno,
    );
    String type = '4-Wheeler';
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
                Text('Register Vehicle', style: AppTheme.display(ctx, size: 19)),
                const SizedBox(height: 14),
                if (widget.member.isCommittee) ...[
                  TextField(
                    controller: houseCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'House Number',
                      prefixIcon: Icon(Icons.home_rounded, color: g.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: plateCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Number Plate',
                    hintText: 'e.g. GJ01AB1234',
                    prefixIcon:
                        Icon(Icons.directions_car_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: ['2-Wheeler', '4-Wheeler', 'EV'].map((t) {
                    return ChoiceChip(
                      label: Text(t),
                      selected: type == t,
                      onSelected: (_) => setModalState(() => type = t),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: modelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Model (optional)',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: slotCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Parking Slot',
                          hintText: 'e.g. P-12',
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
                            if (plateCtrl.text.trim().length < 3 ||
                                (widget.member.isCommittee &&
                                    houseCtrl.text.trim().isEmpty)) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Enter a valid vehicle plate'),
                                ),
                              );
                              return;
                            }
                            setModalState(() => saving = true);
                            try {
                              await ApiService.addVehicle({
                                if (widget.member.isCommittee)
                                  'houseno': houseCtrl.text.trim().toUpperCase(),
                                'plate_no': plateCtrl.text.trim(),
                                'vehicle_type': type,
                                'model': modelCtrl.text.trim(),
                                'parking_slot': slotCtrl.text.trim(),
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
                        : const Text('Save Vehicle'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      plateCtrl.dispose();
      modelCtrl.dispose();
      slotCtrl.dispose();
      houseCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Column(
      children: [
        GrihaSearchHeader(
          controller: _searchCtrl,
          hintText: 'Search plate, flat no, or parking slot...',
          onChanged: (q) => _load(q),
          trailingAction: widget.allowRegister
              ? Tooltip(
                  message: 'Register vehicle',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _openRegisterSheet,
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: g.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.add_rounded, color: g.primary, size: 20),
                    ),
                  ),
                )
              : null,
        ),
        Expanded(
          child: _loading
              ? const GrihaShimmerList(itemCount: 3, cardHeight: 84)
              : RefreshIndicator(
                  onRefresh: () => _load(),
                  child: _error != null
                      ? GrihaErrorState(message: _error!, onRetry: _load)
                      : _vehicles.isEmpty
                          ? const GrihaEmptyState(
                              icon: Icons.directions_car_outlined,
                              title: 'No matching vehicles',
                              subtitle:
                                  'Register resident cars or bikes to look up parking slots quickly.',
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(0, 8, 0, 112),
                              itemCount: _vehicles.length,
                              itemBuilder: (_, i) {
                                final v = _vehicles[i];
                                final canDelete = widget.allowRegister &&
                                    (widget.member.isCommittee ||
                                        v.houseno.toUpperCase() ==
                                            widget.member.houseno.toUpperCase());
                                return Entrance3D(
                                  index: i,
                                  child: Card(
                                    child: ListTile(
                                      leading: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: g.infoBg,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Icon(
                                          v.vehicleType == '2-Wheeler'
                                              ? Icons.two_wheeler_rounded
                                              : v.vehicleType == 'EV'
                                                  ? Icons.electric_car_rounded
                                                  : Icons
                                                      .directions_car_rounded,
                                          color: g.info,
                                        ),
                                      ),
                                      title: Text(
                                        v.plateNo,
                                        style: AppTheme.tabular(
                                          TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: g.textPrimary,
                                          ),
                                        ),
                                      ),
                                      subtitle: Text(
                                        'Unit ${v.houseno}${v.familyname != null ? ' (${v.familyname})' : ''}${v.parkingSlot.isNotEmpty ? ' · Slot ${v.parkingSlot}' : ''}${v.model.isNotEmpty ? ' · ${v.model}' : ''}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: g.textSecondary,
                                        ),
                                      ),
                                      trailing: canDelete
                                          ? IconButton(
                                              icon: Icon(
                                                Icons.delete_outline_rounded,
                                                color: g.danger,
                                                size: 19,
                                              ),
                                              onPressed: () => _deleteVehicle(v),
                                            )
                                          : null,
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

// ── Shared Emergency & Vendor Contacts Directory ─────────────────────────────

class ContactsDirectoryView extends StatefulWidget {
  final bool isCommittee;
  final MemberCredential? member;
  const ContactsDirectoryView({
    super.key,
    required this.isCommittee,
    this.member,
  });

  @override
  State<ContactsDirectoryView> createState() => _ContactsDirectoryViewState();
}

class _ContactsDirectoryViewState extends State<ContactsDirectoryView> {
  List<EmergencyContact> _contacts = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.getContacts();
      if (mounted) {
        setState(() {
          _contacts = data;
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

  Future<void> _dial(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _deleteContact(EmergencyContact c) async {
    if (c.id == null) return;
    try {
      await ApiService.deleteContact(c.id!);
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

  void _openAddContactSheet() {
    final g = context.griha;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final hoursCtrl = TextEditingController(text: '24x7');
    String roleLabel = 'Plumber';
    bool isEmergency = false;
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
                Text('Add Society Contact',
                    style: AppTheme.display(ctx, size: 19)),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Contact Name',
                    prefixIcon: Icon(Icons.person_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Role / Service',
                          isDense: true,
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: roleLabel,
                            isDense: true,
                            items: const [
                              'Plumber',
                              'Electrician',
                              'Security',
                              'Lift Helpline',
                              'Emergency',
                              'Committee',
                              'Other',
                            ]
                                .map((r) => DropdownMenuItem(
                                      value: r,
                                      child: Text(r,
                                          style:
                                              const TextStyle(fontSize: 13)),
                                    ))
                                .toList(),
                            onChanged: (v) =>
                                setModalState(() => roleLabel = v!),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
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
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: isEmergency,
                  onChanged: (v) => setModalState(() => isEmergency = v),
                  title: const Text('Pin as Emergency / SOS contact'),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().isEmpty ||
                                phoneCtrl.text.trim().length < 3) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Name and phone are required'),
                                ),
                              );
                              return;
                            }
                            setModalState(() => saving = true);
                            try {
                              await ApiService.addContact({
                                'name': nameCtrl.text.trim(),
                                'role_label': roleLabel,
                                'phone': phoneCtrl.text.trim(),
                                'available_hours': hoursCtrl.text.trim(),
                                'is_emergency': isEmergency,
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
                        : const Text('Save Contact'),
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
      hoursCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return RefreshIndicator(
      onRefresh: _load,
      child: _loading
          ? const GrihaShimmerList(itemCount: 4, cardHeight: 84)
          : _error != null
              ? GrihaErrorState(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
                  children: [
                    if (widget.member != null)
                      SosContactsBannerCard(member: widget.member!),
                    if (widget.isCommittee) ...[
                      ElevatedButton.icon(
                        onPressed: _openAddContactSheet,
                        icon: const Icon(Icons.add_call),
                        label: const Text('Add Emergency / Vendor Contact'),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (_contacts.isEmpty)
                      const SizedBox(
                        height: 240,
                        child: GrihaEmptyState(
                          icon: Icons.contact_phone_outlined,
                          title: 'No contacts listed',
                          subtitle: 'Society helplines will appear here.',
                        ),
                      )
                    else
                      ...List.generate(_contacts.length, (i) {
                        final c = _contacts[i];
                        final color = c.isEmergency ? g.danger : g.primary;
                        final bg = c.isEmergency
                            ? g.dangerBg
                            : g.primary.withValues(alpha: 0.12);
                        return Entrance3D(
                          index: i,
                          child: Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: bg,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  c.isEmergency
                                      ? Icons.emergency_rounded
                                      : Icons.support_agent_rounded,
                                  color: color,
                                ),
                              ),
                              title: Text(
                                c.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: g.textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                '${c.roleLabel} · ${c.availableHours}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: g.textSecondary,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FilledButton.tonalIcon(
                                    onPressed: () => _dial(c.phone),
                                    icon: const Icon(Icons.call_rounded,
                                        size: 15),
                                    label: Text(
                                      c.phone,
                                      style: AppTheme.tabular(
                                        const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                  if (widget.isCommittee && c.id != null)
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: g.danger,
                                      ),
                                      onPressed: () => _deleteContact(c),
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
