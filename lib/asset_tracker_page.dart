/*
 * asset_tracker_page.dart
 *
 * Feature 4: Asset & AMC Renewal Tracker.
 * Helps committee members monitor equipment Annual Maintenance Contracts
 * (Lifts, Generators, CCTV, Fire Safety, Water Pumps, Solar), receive
 * Expiring Soon / Expired / Service Due alerts, log preventive service visits,
 * call vendors, and renew AMCs before coverage lapses. Residents have read-only
 * visibility into society asset safety compliance.
 */

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

const List<String> _kAssetCategories = [
  'Lift',
  'Generator',
  'CCTV',
  'Fire Safety',
  'Water Pump',
  'Solar',
  'Intercom',
  'Other',
];

class AssetTrackerPage extends StatelessWidget {
  final MemberCredential member;
  const AssetTrackerPage({super.key, required this.member});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Assets & AMC Tracker'),
        flexibleSpace: Container(decoration: g.headerDecoration),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: const [ThemeToggleButton()],
      ),
      body: AssetTrackerView(
        member: member,
        showEmbeddedAddButton: false,
      ),
    );
  }
}

class AssetTrackerView extends StatefulWidget {
  final MemberCredential member;
  final bool showEmbeddedAddButton;
  const AssetTrackerView({
    super.key,
    required this.member,
    this.showEmbeddedAddButton = true,
  });

  @override
  State<AssetTrackerView> createState() => _AssetTrackerViewState();
}

class _AssetTrackerViewState extends State<AssetTrackerView> {
  final _searchCtrl = TextEditingController();
  List<SocietyAsset> _assets = [];
  bool _loading = true;
  String? _error;
  String _selectedFilter = 'All'; // All, Attention, or category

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
      final list = await ApiService.getAssets(
        status: _selectedFilter == 'Attention' ? 'Attention' : null,
        category: (_selectedFilter != 'All' && _selectedFilter != 'Attention')
            ? _selectedFilter
            : null,
      );
      if (!mounted) return;
      setState(() {
        _assets = list;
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

  List<SocietyAsset> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _assets;
    return _assets.where((a) {
      return a.name.toLowerCase().contains(q) ||
          a.category.toLowerCase().contains(q) ||
          a.vendorName.toLowerCase().contains(q) ||
          a.location.toLowerCase().contains(q);
    }).toList();
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'Lift':
        return Icons.elevator_rounded;
      case 'Generator':
        return Icons.electric_bolt_rounded;
      case 'CCTV':
        return Icons.videocam_rounded;
      case 'Fire Safety':
        return Icons.local_fire_department_rounded;
      case 'Water Pump':
        return Icons.water_drop_rounded;
      case 'Solar':
        return Icons.solar_power_rounded;
      case 'Intercom':
        return Icons.settings_phone_rounded;
      default:
        return Icons.build_circle_rounded;
    }
  }

  Future<void> _callVendor(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    await launchUrl(Uri(scheme: 'tel', path: cleaned));
  }

  Future<void> _pickIsoDate(
    BuildContext ctx,
    TextEditingController ctrl, {
    DateTime? initialDate,
  }) async {
    DateTime init = initialDate ?? DateTime.now();
    final raw = ctrl.text.trim();
    if (raw.isNotEmpty) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) init = parsed;
    }
    final picked = await showDatePicker(
      context: ctx,
      initialDate: init,
      firstDate: DateTime(2020),
      lastDate: DateTime(2036),
    );
    if (picked != null) {
      ctrl.text = DateFormat('yyyy-MM-dd').format(picked);
    }
  }

  void _openAssetForm({SocietyAsset? existing}) {
    final g = context.griha;
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final locCtrl = TextEditingController(text: existing?.location ?? '');
    final vendorCtrl = TextEditingController(text: existing?.vendorName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.vendorPhone ?? '');
    final startCtrl = TextEditingController(
      text: existing?.amcStart.isNotEmpty == true
          ? existing!.amcStart
          : DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
    final endCtrl = TextEditingController(
      text: existing?.amcEnd ??
          DateFormat('yyyy-MM-dd')
              .format(DateTime.now().add(const Duration(days: 365))),
    );
    final costCtrl = TextEditingController(
      text: existing != null && existing.annualCost > 0
          ? existing.annualCost.toStringAsFixed(0)
          : '',
    );
    final nextSvcCtrl =
        TextEditingController(text: existing?.nextServiceOn ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    String category = existing?.category ?? _kAssetCategories.first;
    if (!_kAssetCategories.contains(category)) {
      category = 'Other';
    }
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
                  isEdit ? 'Renew / Edit Asset AMC' : 'Add Society Asset',
                  style: AppTheme.display(ctx, size: 19),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Equipment Name',
                    hintText: 'e.g. Tower A Passenger Lift',
                    prefixIcon: Icon(Icons.precision_manufacturing_rounded,
                        color: g.primary),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: _kAssetCategories.map((c) {
                    return ChoiceChip(
                      label: Text(c),
                      selected: category == c,
                      onSelected: (_) => setModalState(() => category = c),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: locCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Location',
                          hintText: 'Tower A / Basement',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Annual Cost (₹)',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: vendorCtrl,
                        decoration: const InputDecoration(
                          labelText: 'AMC Vendor',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Vendor Phone',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: startCtrl,
                        readOnly: true,
                        onTap: () => _pickIsoDate(ctx, startCtrl),
                        decoration: const InputDecoration(
                          labelText: 'AMC Start',
                          suffixIcon: Icon(Icons.calendar_today_rounded, size: 16),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: endCtrl,
                        readOnly: true,
                        onTap: () => _pickIsoDate(ctx, endCtrl),
                        decoration: const InputDecoration(
                          labelText: 'AMC Expiry *',
                          suffixIcon: Icon(Icons.event_rounded, size: 16),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nextSvcCtrl,
                  readOnly: true,
                  onTap: () => _pickIsoDate(
                    ctx,
                    nextSvcCtrl,
                    initialDate: DateTime.now().add(const Duration(days: 90)),
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Next Service Date (optional)',
                    suffixIcon: Icon(Icons.build_rounded, size: 16),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Contract / Service Notes (optional)',
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().length < 2 ||
                                vendorCtrl.text.trim().length < 2 ||
                                endCtrl.text.trim().isEmpty) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Equipment name, vendor, and expiry date are required',
                                  ),
                                ),
                              );
                              return;
                            }
                            setModalState(() => saving = true);
                            final payload = {
                              'name': nameCtrl.text.trim(),
                              'category': category,
                              'location': locCtrl.text.trim(),
                              'vendor_name': vendorCtrl.text.trim(),
                              'vendor_phone': phoneCtrl.text.trim(),
                              'amc_start': startCtrl.text.trim(),
                              'amc_end': endCtrl.text.trim(),
                              'annual_cost':
                                  double.tryParse(costCtrl.text.trim()) ?? 0,
                              'next_service_on': nextSvcCtrl.text.trim(),
                              'notes': notesCtrl.text.trim(),
                            };
                            try {
                              if (isEdit) {
                                await ApiService.updateAsset(
                                  existing.id,
                                  payload,
                                );
                              } else {
                                await ApiService.addAsset(payload);
                              }
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (!ctx.mounted) return;
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(ApiService.friendlyError(e)),
                                  backgroundColor: g.danger,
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
                        : Text(isEdit ? 'Update Asset AMC' : 'Save Asset'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      locCtrl.dispose();
      vendorCtrl.dispose();
      phoneCtrl.dispose();
      startCtrl.dispose();
      endCtrl.dispose();
      costCtrl.dispose();
      nextSvcCtrl.dispose();
      notesCtrl.dispose();
    });
  }

  void _openServiceSheet(SocietyAsset a) {
    final g = context.griha;
    final svcCtrl = TextEditingController(
      text: DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
    final nextCtrl = TextEditingController(
      text: DateFormat('yyyy-MM-dd')
          .format(DateTime.now().add(const Duration(days: 90))),
    );
    final notesCtrl = TextEditingController(text: a.notes);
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
                  'Log Service Visit · ${a.name}',
                  style: AppTheme.display(ctx, size: 18),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: svcCtrl,
                        readOnly: true,
                        onTap: () => _pickIsoDate(ctx, svcCtrl),
                        decoration: const InputDecoration(
                          labelText: 'Serviced On',
                          suffixIcon:
                              Icon(Icons.calendar_today_rounded, size: 16),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: nextCtrl,
                        readOnly: true,
                        onTap: () => _pickIsoDate(ctx, nextCtrl),
                        decoration: const InputDecoration(
                          labelText: 'Next Due On',
                          suffixIcon: Icon(Icons.event_repeat_rounded, size: 16),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Technician Notes',
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            setModalState(() => saving = true);
                            try {
                              await ApiService.logAssetService(
                                a.id,
                                serviceDate: svcCtrl.text.trim(),
                                nextServiceOn: nextCtrl.text.trim(),
                                notes: notesCtrl.text,
                              );
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (!ctx.mounted) return;
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(ApiService.friendlyError(e)),
                                  backgroundColor: g.danger,
                                ),
                              );
                            }
                          },
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Record Service Log'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      svcCtrl.dispose();
      nextCtrl.dispose();
      notesCtrl.dispose();
    });
  }

  Future<void> _confirmDelete(SocietyAsset a) async {
    final g = context.griha;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Asset Record?'),
        content: Text('Remove "${a.name}" (${a.vendorName}) from tracker?'),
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
      await ApiService.deleteAsset(a.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed ${a.name}')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiService.friendlyError(e)),
          backgroundColor: g.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final items = _filtered;
    final attentionCount = _assets.where((a) => a.needsAttention).length;
    final totalAnnualCost =
        _assets.fold<double>(0, (sum, a) => sum + a.annualCost);

    return Scaffold(
      backgroundColor: g.background,
      floatingActionButton: widget.member.canManageAssets &&
              !widget.showEmbeddedAddButton
          ? FloatingActionButton.extended(
              onPressed: () => _openAssetForm(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Asset'),
            )
          : null,
      body: Column(
        children: [
          GrihaSearchHeader(
            controller: _searchCtrl,
            hintText: 'Search lift, generator, CCTV, vendor...',
            onChanged: (_) => setState(() {}),
            trailingAction:
                widget.showEmbeddedAddButton && widget.member.canManageAssets
                    ? Tooltip(
                        message: 'Add Asset / AMC',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _openAssetForm(),
                          child: Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: g.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(Icons.add_rounded,
                                color: g.primary, size: 20),
                          ),
                        ),
                      )
                    : null,
          ),
          if (!_loading && _error == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
              child: Row(
                children: [
                  _MiniMetricTile(
                    label: 'Assets',
                    value: '${_assets.length}',
                    color: g.primary,
                    bg: g.primary.withValues(alpha: 0.12),
                  ),
                  const SizedBox(width: 8),
                  _MiniMetricTile(
                    label: 'Needs Attention',
                    value: '$attentionCount',
                    color: attentionCount > 0 ? g.danger : g.success,
                    bg: attentionCount > 0 ? g.dangerBg : g.successBg,
                  ),
                  const SizedBox(width: 8),
                  _MiniMetricTile(
                    label: 'Annual AMC',
                    value: '₹${NumberFormat('#,##0').format(totalAnnualCost)}',
                    color: g.accent,
                    bg: g.accentSoft,
                  ),
                ],
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                for (final f in ['All', 'Attention', ..._kAssetCategories]) ...[
                  ChoiceChip(
                    label: Text(f == 'Attention' ? 'Expiring / Due' : f),
                    selected: _selectedFilter == f,
                    onSelected: (_) {
                      if (_selectedFilter == f) return;
                      setState(() => _selectedFilter = f);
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
                ? const GrihaShimmerList(itemCount: 3, cardHeight: 130)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _error != null
                        ? GrihaErrorState(message: _error!, onRetry: _load)
                        : items.isEmpty
                            ? GrihaEmptyState(
                                icon: Icons.build_circle_outlined,
                                title: 'No assets tracked yet',
                                subtitle: widget.member.isCommittee
                                    ? 'Tap + Add Asset to track lifts, generators, CCTV & fire AMCs.'
                                    : 'Society equipment AMC records will appear here.',
                              )
                            : ListView.builder(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 6, 16, 96),
                                itemCount: items.length,
                                itemBuilder: (_, i) {
                                  final a = items[i];
                                  final statusColor = a.isExpired
                                      ? g.danger
                                      : a.isExpiringSoon
                                          ? g.warningFg
                                          : g.success;
                                  final statusBg = a.isExpired
                                      ? g.dangerBg
                                      : a.isExpiringSoon
                                          ? g.warningBg
                                          : g.successBg;
                                  final daysLabel = a.daysToExpiry == null
                                      ? a.amcStatus
                                      : a.daysToExpiry! < 0
                                          ? 'Expired ${a.daysToExpiry!.abs()}d ago'
                                          : a.daysToExpiry! <= 30
                                              ? 'Renews in ${a.daysToExpiry}d'
                                              : 'Active (${a.daysToExpiry}d)';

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
                                                    color: statusBg,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                  ),
                                                  child: Icon(
                                                    _categoryIcon(a.category),
                                                    color: statusColor,
                                                    size: 20,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              a.name,
                                                              style: TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                fontSize: 14.5,
                                                                color: g
                                                                    .textPrimary,
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 6),
                                                          GrihaStatusBadge(
                                                            label: daysLabel,
                                                            color: statusColor,
                                                            background:
                                                                statusBg,
                                                          ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 3),
                                                      Text(
                                                        '${a.category}'
                                                        '${a.location.isNotEmpty ? ' · ${a.location}' : ''}'
                                                        ' · ${a.vendorName}',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              g.textSecondary,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        'AMC Ends: ${a.amcEnd}'
                                                        '${a.annualCost > 0 ? ' · ₹${NumberFormat('#,##0').format(a.annualCost)}/yr' : ''}',
                                                        style: AppTheme.tabular(
                                                          TextStyle(
                                                            fontSize: 11.5,
                                                            color:
                                                                g.textSecondary,
                                                          ),
                                                        ),
                                                      ),
                                                      if (a.lastServiceOn
                                                              .isNotEmpty ||
                                                          a.nextServiceOn
                                                              .isNotEmpty)
                                                        Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .only(top: 2),
                                                          child: Text(
                                                            '${a.lastServiceOn.isNotEmpty ? 'Last Svc: ${a.lastServiceOn}' : ''}'
                                                            '${a.lastServiceOn.isNotEmpty && a.nextServiceOn.isNotEmpty ? ' · ' : ''}'
                                                            '${a.nextServiceOn.isNotEmpty ? 'Next Due: ${a.nextServiceOn}' : ''}',
                                                            style: AppTheme
                                                                .tabular(
                                                              TextStyle(
                                                                fontSize: 11.5,
                                                                fontWeight:
                                                                    a.serviceDue
                                                                        ? FontWeight
                                                                            .w700
                                                                        : FontWeight
                                                                            .w400,
                                                                color: a.serviceDue
                                                                    ? g.danger
                                                                    : g.textSecondary,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      if (a.notes.isNotEmpty)
                                                        Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .only(top: 4),
                                                          child: Text(
                                                            a.notes,
                                                            style: TextStyle(
                                                              fontSize: 12,
                                                              color:
                                                                  g.textPrimary,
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
                                              children: [
                                                if (a.vendorPhone.isNotEmpty)
                                                  OutlinedButton.icon(
                                                    style: OutlinedButton
                                                        .styleFrom(
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                    ),
                                                    onPressed: () =>
                                                        _callVendor(
                                                            a.vendorPhone),
                                                    icon: const Icon(
                                                        Icons.call_rounded,
                                                        size: 15),
                                                    label: Text(a.vendorPhone),
                                                  ),
                                                if (widget.member.canManageAssets) ...[
                                                  OutlinedButton.icon(
                                                    style: OutlinedButton
                                                        .styleFrom(
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                    ),
                                                    onPressed: () =>
                                                        _openServiceSheet(a),
                                                    icon: const Icon(
                                                        Icons.build_rounded,
                                                        size: 15),
                                                    label: const Text(
                                                        'Log Service'),
                                                  ),
                                                  FilledButton.tonalIcon(
                                                    style: FilledButton
                                                        .styleFrom(
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                    ),
                                                    onPressed: () =>
                                                        _openAssetForm(
                                                            existing: a),
                                                    icon: const Icon(
                                                        Icons.autorenew_rounded,
                                                        size: 15),
                                                    label: const Text(
                                                        'Renew / Edit'),
                                                  ),
                                                  IconButton(
                                                    tooltip: 'Delete asset',
                                                    icon: Icon(
                                                      Icons
                                                          .delete_outline_rounded,
                                                      color: g.danger,
                                                      size: 19,
                                                    ),
                                                    onPressed: () =>
                                                        _confirmDelete(a),
                                                  ),
                                                ],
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
      ),
    );
  }
}

class _MiniMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Color bg;

  const _MiniMetricTile({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: AppTheme.tabular(
                TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: color,
                ),
              ),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              label,
              style: TextStyle(fontSize: 10.5, color: g.textSecondary),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
