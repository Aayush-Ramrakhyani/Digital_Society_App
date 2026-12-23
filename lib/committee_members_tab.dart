/*
 * committee_members_tab.dart
 *
 * Committee directory of all registered households. Supports live search,
 * switching between List View and an interactive 3D Isometric Wing/Tower Grid,
 * tap-to-call family contacts via url_launcher, and inline family-member
 * additions for an existing household.
 */

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'add_member_page.dart';
import 'widgets/griha_widgets.dart';

class CommitteeMembersTab extends StatefulWidget {
  final MemberCredential? member;
  const CommitteeMembersTab({super.key, this.member});

  @override
  State<CommitteeMembersTab> createState() => CommitteeMembersTabState();
}

class CommitteeMembersTabState extends State<CommitteeMembersTab> {
  final _searchCtrl = TextEditingController();
  bool get _canManage => widget.member?.canManageMembers ?? true;
  bool get _canManageRoles => widget.member?.canManageRoles ?? false;
  List<MemberWithFamily> _members = [];
  List<MemberWithFamily> _filtered = [];
  bool _loading = true;
  String? _error;
  bool _towerView = false;
  String _search = '';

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
      final data = await ApiService.getAllDetails();
      if (mounted) {
        setState(() {
          _members = data;
          _applySearch(_search);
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

  void _applySearch(String q) {
    _search = q;
    final query = q.toLowerCase();
    _filtered = _members
        .where(
          (m) =>
              m.houseno.toLowerCase().contains(query) ||
              m.familyname.toLowerCase().contains(query),
        )
        .toList();
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _openMemberFormSheet(
    MemberWithFamily household, {
    FamilyMember? existing,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MemberFormSheet(
        household: household,
        existing: existing,
        onSaved: load,
      ),
    );
  }

  Future<void> _deleteFamilyMember(FamilyMember f) async {
    if (f.id == null) return;
    final g = context.griha;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Remove Member'),
        content: Text('Remove "${f.name}" from this household?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: g.danger),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ApiService.deleteFamilyMember(f.id!);
      load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e'), backgroundColor: g.danger),
        );
      }
    }
  }

  Future<void> _deleteHousehold(MemberWithFamily household) async {
    final g = context.griha;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Household'),
        content: Text(
          'Delete ${household.familyname} (${household.houseno}) and all its members, complaints, and fee records?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: g.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ApiService.deleteMember(household.houseno);
      load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e'), backgroundColor: g.danger),
        );
      }
    }
  }

  void _openRoleManagerSheet() {
    final g = context.griha;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.78,
        ),
        decoration: BoxDecoration(
          color: g.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: g.surfaceBorder),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: _RoleDirectorySheetBody(
          currentUser: widget.member!,
          onChanged: load,
        ),
      ),
    );
  }

  void _openTowerUnitSheet(MemberWithFamily household) {
    final g = context.griha;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        decoration: BoxDecoration(
          color: g.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: g.surfaceBorder),
        ),
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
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
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: g.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      household.houseno,
                      style: AppTheme.tabular(
                        TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: g.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          household.familyname,
                          style: AppTheme.display(context, size: 18),
                        ),
                        Text(
                          '${household.family.length} registered member${household.family.length == 1 ? '' : 's'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: g.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_canManage)
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _openMemberFormSheet(household);
                      },
                      icon: const Icon(Icons.person_add_rounded, size: 16),
                      label: const Text('Add'),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(color: g.divider),
              if (household.family.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No individual members added for this unit yet.',
                    style: TextStyle(color: g.textSecondary, fontSize: 13),
                  ),
                )
              else
                ...household.family.map(
                  (f) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: g.accentSoft,
                      child: Icon(
                        f.gender.toLowerCase() == 'female'
                            ? Icons.face_3_rounded
                            : Icons.face_rounded,
                        color: g.warningFg,
                      ),
                    ),
                    title: Text(f.name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${f.age} yrs · ${f.gender}'),
                    trailing: f.contactno.isNotEmpty
                        ? IconButton(
                            tooltip: 'Call ${f.contactno}',
                            icon: Icon(Icons.call_rounded, color: g.success),
                            onPressed: () => _callPhone(f.contactno),
                          )
                        : null,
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
    return Scaffold(
      backgroundColor: g.background,
      body: Column(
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
                      'View Only · Household registry managed by Secretary & Chairman',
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
            hintText: 'Search by house no or family name...',
            onChanged: (q) => setState(() => _applySearch(q)),
            trailingAction: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_canManageRoles) ...[
                  Tooltip(
                    message: 'Committee Roles & Appointments',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _openRoleManagerSheet,
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: g.accentSoft,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: g.accent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Icon(
                          Icons.admin_panel_settings_rounded,
                          color: g.accent,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Tooltip(
                  message: _towerView ? 'Switch to List View' : '3D Wing Explorer',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _towerView = !_towerView),
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: _towerView
                            ? g.primary.withValues(alpha: 0.16)
                            : g.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _towerView ? g.primary : g.surfaceBorder,
                        ),
                      ),
                      child: Icon(
                        _towerView
                            ? Icons.view_list_rounded
                            : Icons.view_in_ar_rounded,
                        color: _towerView ? g.primary : g.textSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const GrihaShimmerList(itemCount: 4, cardHeight: 88)
                : RefreshIndicator(
                    onRefresh: load,
                    child: _error != null
                        ? GrihaErrorState(message: _error!, onRetry: load)
                        : _filtered.isEmpty
                        ? GrihaEmptyState(
                            icon: Icons.people_outline_rounded,
                            title: 'No households found',
                            subtitle: _search.isNotEmpty
                                ? 'No family matches "$_search".'
                                : 'Tap Add Family below to register residents.',
                          )
                        : _towerView
                            ? _build3DTowerExplorer()
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                    0, 8, 0, 112),
                                itemCount: _filtered.length,
                                itemBuilder: (_, i) => Entrance3D(
                                  index: i,
                                  child: _MemberTile(
                                    member: _filtered[i],
                                    canManage: _canManage,
                                    onCall: _callPhone,
                                    onAddMember: () =>
                                        _openMemberFormSheet(_filtered[i]),
                                    onEditMember: (f) => _openMemberFormSheet(
                                      _filtered[i],
                                      existing: f,
                                    ),
                                    onDeleteMember: _deleteFamilyMember,
                                    onDeleteHousehold: () =>
                                        _deleteHousehold(_filtered[i]),
                                  ),
                                ),
                              ),
                  ),
          ),
        ],
      ),
      floatingActionButton: _canManage
          ? FloatingActionButton.extended(
              onPressed: () async {
                final added = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => AddMemberPage(currentUser: widget.member),
                  ),
                );
                if (added == true) load();
              },
              icon: const Icon(Icons.person_add_rounded),
              label: const Text('Add Family'),
            )
          : null,
    );
  }

  Widget _build3DTowerExplorer() {
    final g = context.griha;
    final wings = <String, List<MemberWithFamily>>{};
    for (final m in _filtered) {
      final match = RegExp(r'^([A-Za-z]+)').firstMatch(m.houseno);
      final wing = match != null ? 'Wing ${match.group(1)!.toUpperCase()}' : 'Units';
      wings.putIfAbsent(wing, () => []).add(m);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: g.infoBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: g.info.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Icon(Icons.view_in_ar_rounded, color: g.info, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '3D Wing Explorer · Tap any flat block to inspect residents or call.',
                  style: TextStyle(fontSize: 12.5, color: g.info),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...wings.entries.map((entry) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10, left: 4),
                child: Text(
                  '${entry.key} (${entry.value.length} units)',
                  style: AppTheme.display(context, size: 16),
                ),
              ),
              Tilt3DCard(
                maxTilt: 0.08,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: g.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: g.surfaceBorder),
                    boxShadow: [
                      BoxShadow(
                        color: g.cardShadow,
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: entry.value.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.05,
                    ),
                    itemBuilder: (_, idx) {
                      final unit = entry.value[idx];
                      final hasMembers = unit.family.isNotEmpty;
                      return GestureDetector(
                        onTap: () => _openTowerUnitSheet(unit),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: hasMembers
                                  ? [
                                      g.primary.withValues(alpha: 0.14),
                                      g.primaryLight.withValues(alpha: 0.06),
                                    ]
                                  : [g.background, g.surfaceElevated],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border(
                              bottom: BorderSide(
                                color: hasMembers ? g.primary : g.divider,
                                width: 4,
                              ),
                              right: BorderSide(
                                color: hasMembers
                                    ? g.primary.withValues(alpha: 0.65)
                                    : g.divider,
                                width: 2.5,
                              ),
                              top: BorderSide(color: g.surfaceBorder),
                              left: BorderSide(color: g.surfaceBorder),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      unit.houseno,
                                      style: AppTheme.tabular(
                                        TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: g.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: hasMembers ? g.success : g.accent,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Text(
                                unit.familyname,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: g.textPrimary,
                                ),
                              ),
                              Text(
                                '${unit.family.length} mem.',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: g.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 18),
            ],
          );
        }),
      ],
    );
  }
}

class _MemberTile extends StatelessWidget {
  final MemberWithFamily member;
  final bool canManage;
  final Future<void> Function(String phone) onCall;
  final VoidCallback onAddMember;
  final void Function(FamilyMember member) onEditMember;
  final void Function(FamilyMember member) onDeleteMember;
  final VoidCallback onDeleteHousehold;

  const _MemberTile({
    required this.member,
    this.canManage = true,
    required this.onCall,
    required this.onAddMember,
    required this.onEditMember,
    required this.onDeleteMember,
    required this.onDeleteHousehold,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: g.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(
                member.houseno,
                style: AppTheme.tabular(
                  TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    color: g.primary,
                  ),
                ),
              ),
            ),
          ),
          title: Text(
            member.familyname,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: g.textPrimary,
            ),
          ),
          subtitle: Text(
            'House ${member.houseno} · ${member.family.length} member${member.family.length == 1 ? '' : 's'}',
            style: TextStyle(fontSize: 12, color: g.textSecondary),
          ),
          childrenPadding: const EdgeInsets.only(bottom: 10),
          children: [
            if (member.family.isEmpty)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Text(
                  'No family members added.',
                  style: TextStyle(fontSize: 13, color: g.textSecondary),
                ),
              )
            else
              ...member.family.map(
                (f) => ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
                  dense: true,
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: g.accentSoft,
                    child: Icon(
                      f.gender.toLowerCase() == 'female'
                          ? Icons.face_3_rounded
                          : Icons.face_rounded,
                      color: g.warningFg,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    f.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: g.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    '${f.age} yrs · ${f.gender}',
                    style: TextStyle(fontSize: 12, color: g.textSecondary),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (f.contactno.isNotEmpty)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => onCall(f.contactno),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: g.successBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.call_rounded,
                                    size: 13, color: g.success),
                                const SizedBox(width: 4),
                                Text(
                                  f.contactno,
                                  style: AppTheme.tabular(
                                    TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: g.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (canManage && f.id != null) ...[
                        IconButton(
                          tooltip: 'Edit member',
                          icon: Icon(Icons.edit_outlined,
                              size: 17, color: g.primary),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => onEditMember(f),
                        ),
                        IconButton(
                          tooltip: 'Remove member',
                          icon: Icon(Icons.delete_outline_rounded,
                              size: 17, color: g.danger),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => onDeleteMember(f),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (canManage)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: onDeleteHousehold,
                      style: TextButton.styleFrom(foregroundColor: g.danger),
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: const Text('Delete Unit',
                          style: TextStyle(fontSize: 12.5)),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: onAddMember,
                      icon:
                          const Icon(Icons.person_add_alt_1_rounded, size: 16),
                      label: const Text('Add Member',
                          style: TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MemberFormSheet extends StatefulWidget {
  final MemberWithFamily household;
  final FamilyMember? existing;
  final VoidCallback onSaved;

  const _MemberFormSheet({
    required this.household,
    this.existing,
    required this.onSaved,
  });

  @override
  State<_MemberFormSheet> createState() => _MemberFormSheetState();
}

class _MemberFormSheetState extends State<_MemberFormSheet> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  String _gender = 'Male';
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final f = widget.existing!;
      _nameCtrl.text = f.name;
      _ageCtrl.text = f.age;
      _contactCtrl.text = f.contactno;
      if (['Male', 'Female', 'Other'].contains(f.gender)) {
        _gender = f.gender;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter member name')),
      );
      return;
    }
    final ageRaw = _ageCtrl.text.trim();
    if (ageRaw.isNotEmpty) {
      final parsedAge = int.tryParse(ageRaw);
      if (parsedAge == null || parsedAge < 0 || parsedAge > 120) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid age (0–120)')),
        );
        return;
      }
    }
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await ApiService.updateFamilyMember(widget.existing!.id!, {
          'name': _nameCtrl.text.trim(),
          'contactno': _contactCtrl.text.trim(),
          'age': _ageCtrl.text.trim(),
          'gender': _gender,
        });
      } else {
        await ApiService.addFamilyMember({
          'houseno': widget.household.houseno,
          'name': _nameCtrl.text.trim(),
          'contactno': _contactCtrl.text.trim(),
          'age': _ageCtrl.text.trim(),
          'gender': _gender,
        });
      }
      if (!mounted) return;
      Navigator.pop(context);
      widget.onSaved();
      show3DSuccessDialog(
        context,
        title: _isEdit ? 'Member Updated' : 'Member Added',
        subtitle: _isEdit
            ? 'Updated details for ${_nameCtrl.text.trim()}.'
            : '${_nameCtrl.text.trim()} was added to ${widget.household.houseno}.',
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
        MediaQuery.of(context).viewInsets.bottom + 24,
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
              '${_isEdit ? 'Edit' : 'Add'} Member · ${widget.household.houseno}',
              style: AppTheme.display(context, size: 18),
            ),
            Text(
              widget.household.familyname,
              style: TextStyle(fontSize: 13, color: g.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: 'Full Name',
                prefixIcon: Icon(Icons.person_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ageCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Age',
                      prefixIcon: Icon(Icons.cake_rounded, color: g.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Gender',
                      isDense: true,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _gender,
                        isDense: true,
                        items: ['Male', 'Female', 'Other']
                            .map(
                              (val) => DropdownMenuItem(
                                value: val,
                                child: Text(val),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _gender = v!),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _contactCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Contact Number',
                prefixIcon: Icon(Icons.phone_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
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
                    : const Text('Save Member'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleDirectorySheetBody extends StatefulWidget {
  final MemberCredential currentUser;
  final VoidCallback onChanged;

  const _RoleDirectorySheetBody({
    required this.currentUser,
    required this.onChanged,
  });

  @override
  State<_RoleDirectorySheetBody> createState() =>
      _RoleDirectorySheetBodyState();
}

class _RoleDirectorySheetBodyState extends State<_RoleDirectorySheetBody> {
  List<MemberCredential> _accounts = [];
  bool _loading = true;
  String? _error;
  String? _busyHouse;

  static const _roles = [
    ('chairman', 'Chairman'),
    ('secretary', 'Secretary'),
    ('treasurer', 'Treasurer'),
    ('joint_secretary', 'Joint Secretary'),
    ('facility', 'Facility Head'),
    ('guard', 'Gate Guard'),
    ('member', 'Resident'),
  ];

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
      final list = await ApiService.getMembers();
      if (!mounted) return;
      setState(() {
        _accounts = list;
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

  Future<void> _changeRole(MemberCredential acct, String newRole) async {
    if (acct.role == newRole) return;
    setState(() => _busyHouse = acct.houseno);
    try {
      await ApiService.updateMember(acct.houseno, {'role': newRole});
      if (!mounted) return;
      widget.onChanged();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${acct.houseno} assigned as ${newRole.replaceAll('_', ' ')}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiService.friendlyError(e)),
          backgroundColor: context.griha.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _busyHouse = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Column(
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
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(Icons.admin_panel_settings_rounded, color: g.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Committee Roles & Appointments',
                style: AppTheme.display(context, size: 18),
              ),
            ),
            IconButton(
              icon: Icon(Icons.refresh_rounded, color: g.textSecondary),
              onPressed: _load,
            ),
          ],
        ),
        Text(
          'Only Chairman can appoint or reassign committee office-bearer roles.',
          style: TextStyle(fontSize: 12, color: g.textSecondary),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const GrihaShimmerList(itemCount: 4, cardHeight: 68)
              : _error != null
                  ? GrihaErrorState(message: _error!, onRetry: _load)
                  : ListView.separated(
                      itemCount: _accounts.length,
                      separatorBuilder: (_, __) => Divider(color: g.divider),
                      itemBuilder: (_, i) {
                        final acct = _accounts[i];
                        final isSelf = acct.houseno.toUpperCase() ==
                            widget.currentUser.houseno.toUpperCase();
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: acct.isCommittee
                                  ? g.accentSoft
                                  : g.background,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              acct.houseno,
                              style: AppTheme.tabular(
                                TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11.5,
                                  color: acct.isCommittee
                                      ? g.accent
                                      : g.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          title: Text(
                            acct.familyname,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: Text(
                            acct.roleDisplayTitle,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: acct.isCommittee
                                  ? g.primary
                                  : g.textSecondary,
                              fontWeight: acct.isCommittee
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                          trailing: isSelf
                              ? GrihaStatusBadge(
                                  label: 'YOU',
                                  color: g.primary,
                                  background:
                                      g.primary.withValues(alpha: 0.12),
                                )
                              : DropdownButton<String>(
                                  value: _roles.any((r) => r.$1 == acct.role)
                                      ? acct.role
                                      : 'member',
                                  onChanged: _busyHouse == acct.houseno
                                      ? null
                                      : (val) {
                                          if (val != null) {
                                            _changeRole(acct, val);
                                          }
                                        },
                                  items: _roles
                                      .map(
                                        (r) => DropdownMenuItem(
                                          value: r.$1,
                                          child: Text(
                                            r.$2,
                                            style:
                                                const TextStyle(fontSize: 12),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
