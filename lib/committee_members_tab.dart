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
  const CommitteeMembersTab({super.key});

  @override
  State<CommitteeMembersTab> createState() => CommitteeMembersTabState();
}

class CommitteeMembersTabState extends State<CommitteeMembersTab> {
  final _searchCtrl = TextEditingController();
  List<MemberWithFamily> _members = [];
  List<MemberWithFamily> _filtered = [];
  bool _loading = true;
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
    setState(() => _loading = true);
    try {
      final data = await ApiService.getAllDetails();
      if (mounted) {
        setState(() {
          _members = data;
          _applySearch(_search);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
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

  void _openAddFamilyMemberSheet(MemberWithFamily household) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _QuickAddMemberSheet(
        household: household,
        onSaved: load,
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
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _openAddFamilyMemberSheet(household);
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
          GrihaSearchHeader(
            controller: _searchCtrl,
            hintText: 'Search by house no or family name...',
            onChanged: (q) => setState(() => _applySearch(q)),
            trailingAction: Tooltip(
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
          ),
          Expanded(
            child: _loading
                ? const GrihaShimmerList(itemCount: 4, cardHeight: 88)
                : RefreshIndicator(
                    onRefresh: load,
                    child: _filtered.isEmpty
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
                                    onCall: _callPhone,
                                    onAddMember: () =>
                                        _openAddFamilyMemberSheet(_filtered[i]),
                                  ),
                                ),
                              ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final added = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => const AddMemberPage()),
          );
          if (added == true) load();
        },
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('Add Family'),
      ),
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
  final Future<void> Function(String phone) onCall;
  final VoidCallback onAddMember;

  const _MemberTile({
    required this.member,
    required this.onCall,
    required this.onAddMember,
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
                  trailing: f.contactno.isNotEmpty
                      ? InkWell(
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
                        )
                      : null,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onAddMember,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                  label: const Text('Add Family Member',
                      style: TextStyle(fontSize: 12.5)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAddMemberSheet extends StatefulWidget {
  final MemberWithFamily household;
  final VoidCallback onSaved;

  const _QuickAddMemberSheet({
    required this.household,
    required this.onSaved,
  });

  @override
  State<_QuickAddMemberSheet> createState() => _QuickAddMemberSheetState();
}

class _QuickAddMemberSheetState extends State<_QuickAddMemberSheet> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  String _gender = 'Male';
  bool _saving = false;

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
    setState(() => _saving = true);
    try {
      await ApiService.addFamilyMember({
        'houseno': widget.household.houseno,
        'name': _nameCtrl.text.trim(),
        'contactno': _contactCtrl.text.trim(),
        'age': _ageCtrl.text.trim(),
        'gender': _gender,
      });
      if (!mounted) return;
      Navigator.pop(context);
      widget.onSaved();
      show3DSuccessDialog(
        context,
        title: 'Member Added',
        subtitle:
            '${_nameCtrl.text.trim()} was added to ${widget.household.houseno}.',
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
              'Add Member · ${widget.household.houseno}',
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
