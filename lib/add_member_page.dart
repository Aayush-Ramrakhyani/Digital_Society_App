/*
 * add_member_page.dart
 *
 * Two-step form for registering a new household and its family members.
 * Uses a smooth 3D AnimatedSwitcher perspective transition between steps,
 * Entrance3D animations for dynamically added member rows, proper controller
 * disposal on row removal, and a 3D confirmation dialog on save.
 */

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class AddMemberPage extends StatefulWidget {
  final MemberCredential? currentUser;
  const AddMemberPage({super.key, this.currentUser});

  @override
  State<AddMemberPage> createState() => _AddMemberPageState();
}

class _AddMemberPageState extends State<AddMemberPage> {
  final _houseCtrl = TextEditingController();
  final _familyCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  String _role = 'member';
  bool _saving = false;
  int _step = 0;
  String _houseno = '';
  final List<_FamilyForm> _forms = [];

  @override
  void dispose() {
    _houseCtrl.dispose();
    _familyCtrl.dispose();
    _passCtrl.dispose();
    for (final f in _forms) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _submitHouse() async {
    final houseno = _houseCtrl.text.trim().toUpperCase();
    final family = _familyCtrl.text.trim();
    final pass = _passCtrl.text.trim();
    if (houseno.isEmpty || family.isEmpty || pass.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiService.addMember({
        'houseno': houseno,
        'familyname': family,
        'totalmembers': 0,
        'password': pass,
        'role': _role,
      });
      setState(() {
        _houseno = houseno;
        _step = 1;
        _saving = false;
        if (_forms.isEmpty) _forms.add(_FamilyForm());
      });
    } catch (e) {
      setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$e'),
            backgroundColor: context.griha.danger,
          ),
        );
      }
    }
  }

  Future<void> _submitMembers() async {
    setState(() => _saving = true);
    int added = 0;
    for (final f in _forms) {
      if (f.name.text.trim().isEmpty) continue;
      try {
        await ApiService.addFamilyMember({
          'houseno': _houseno,
          'name': f.name.text.trim(),
          'contactno': f.contact.text.trim(),
          'age': f.age.text.trim(),
          'gender': f.gender,
        });
        added++;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _saving = false);
    await show3DSuccessDialog(
      context,
      title: 'Household Registered',
      subtitle: added > 0
          ? '$_houseno added with $added member${added == 1 ? '' : 's'}.'
          : '$_houseno added to directory.',
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Scaffold(
      appBar: AppBar(
        title: Text(_step == 0 ? 'Add New Family' : 'Add Members'),
        flexibleSpace: Container(decoration: g.headerDecoration),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => _step == 1
              ? setState(() => _step = 0)
              : Navigator.of(context).pop(),
        ),
        actions: const [ThemeToggleButton()],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        transitionBuilder: (child, anim) {
          final rot = Tween<double>(begin: math.pi / 8, end: 0).animate(anim);
          return AnimatedBuilder(
            animation: anim,
            builder: (_, c) => Opacity(
              opacity: anim.value,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY(rot.value),
                child: c,
              ),
            ),
            child: child,
          );
        },
        child: _step == 0
            ? KeyedSubtree(key: const ValueKey(0), child: _buildStep0())
            : KeyedSubtree(key: const ValueKey(1), child: _buildStep1()),
      ),
    );
  }

  Widget _buildStep0() {
    final g = context.griha;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const _StepBar(current: 0),
          const SizedBox(height: 26),
          TextField(
            controller: _houseCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'House Number',
              hintText: 'e.g. A101',
              prefixIcon: Icon(Icons.home_rounded, color: g.primary),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _familyCtrl,
            decoration: InputDecoration(
              labelText: 'Family Name',
              hintText: 'e.g. Sharma Family',
              prefixIcon: Icon(Icons.family_restroom_rounded, color: g.primary),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _passCtrl,
            decoration: InputDecoration(
              labelText: 'Login Password',
              hintText: 'Password for this family to login',
              prefixIcon: Icon(Icons.lock_rounded, color: g.primary),
            ),
          ),
          if (widget.currentUser != null &&
              (widget.currentUser!.canManageRoles ||
                  widget.currentUser!.isSecretary)) ...[
            const SizedBox(height: 16),
            InputDecorator(
              decoration: InputDecoration(
                labelText: 'Account Role',
                prefixIcon:
                    Icon(Icons.badge_outlined, color: g.primary),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _role,
                  isExpanded: true,
                  items: (widget.currentUser!.canManageRoles
                          ? const [
                              ('member', 'Resident Household'),
                              ('guard', 'Gate Guard'),
                              ('facility', 'Facility Head'),
                              ('joint_secretary', 'Joint Secretary'),
                              ('treasurer', 'Treasurer'),
                              ('secretary', 'Secretary'),
                              ('chairman', 'Chairman'),
                            ]
                          : const [
                              ('member', 'Resident Household'),
                              ('guard', 'Gate Guard'),
                            ])
                      .map(
                        (r) => DropdownMenuItem(
                          value: r.$1,
                          child: Text(r.$2),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _role = v);
                  },
                ),
              ),
            ),
          ],
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _submitHouse,
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.arrow_forward_rounded),
              label: const Text('Next: Add Members'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    final g = context.griha;
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: _StepBar(current: 1),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'House: $_houseno',
                      style: AppTheme.tabular(
                        TextStyle(
                          fontWeight: FontWeight.bold,
                          color: g.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      'Add family members (optional)',
                      style: TextStyle(fontSize: 12, color: g.textSecondary),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _forms.add(_FamilyForm())),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Row'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _forms.length,
            itemBuilder: (_, i) => Entrance3D(
              index: i,
              child: _FamilyFormWidget(
                form: _forms[i],
                index: i + 1,
                onRemove: _forms.length > 1
                    ? () => setState(() => _forms.removeAt(i).dispose())
                    : null,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Skip'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _saving ? null : _submitMembers,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Save All'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepBar extends StatelessWidget {
  final int current;
  const _StepBar({required this.current});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Row(
      children: [
        _StepDot(
          label: '1',
          text: 'House Info',
          active: current == 0,
          done: current > 0,
        ),
        Expanded(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: 3,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: current > 0 ? g.primary : g.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        _StepDot(
          label: '2',
          text: 'Members',
          active: current == 1,
          done: false,
        ),
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  final String label;
  final String text;
  final bool active;
  final bool done;
  const _StepDot({
    required this.label,
    required this.text,
    required this.active,
    required this.done,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: active || done ? g.primary : g.surfaceElevated,
            shape: BoxShape.circle,
            border: Border.all(
              color: active || done ? g.primary : g.surfaceBorder,
            ),
          ),
          child: Center(
            child: done
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 16)
                : Text(
                    label,
                    style: TextStyle(
                      color: active ? Colors.white : g.textSecondary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            color: active ? g.primary : g.textSecondary,
            fontWeight: active ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}

class _FamilyForm {
  final name = TextEditingController();
  final contact = TextEditingController();
  final age = TextEditingController();
  String gender = 'Male';

  void dispose() {
    name.dispose();
    contact.dispose();
    age.dispose();
  }
}

class _FamilyFormWidget extends StatefulWidget {
  final _FamilyForm form;
  final int index;
  final VoidCallback? onRemove;
  const _FamilyFormWidget({
    required this.form,
    required this.index,
    this.onRemove,
  });

  @override
  State<_FamilyFormWidget> createState() => _FamilyFormWidgetState();
}

class _FamilyFormWidgetState extends State<_FamilyFormWidget> {
  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: g.surfaceBorder),
        boxShadow: [
          BoxShadow(color: g.cardShadow, blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'Member ${widget.index}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: g.textPrimary,
                ),
              ),
              const Spacer(),
              if (widget.onRemove != null)
                GestureDetector(
                  onTap: widget.onRemove,
                  child: Icon(
                    Icons.remove_circle_rounded,
                    color: g.danger,
                    size: 22,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: widget.form.name,
            decoration: InputDecoration(
              labelText: 'Full Name',
              isDense: true,
              prefixIcon: Icon(Icons.person_rounded, color: g.primary, size: 20),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.form.age,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Age',
                    isDense: true,
                    prefixIcon:
                        Icon(Icons.cake_rounded, color: g.primary, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InputDecorator(
                  decoration:
                      const InputDecoration(labelText: 'Gender', isDense: true),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: widget.form.gender,
                      isDense: true,
                      items: ['Male', 'Female', 'Other']
                          .map(
                            (val) => DropdownMenuItem(
                              value: val,
                              child:
                                  Text(val, style: const TextStyle(fontSize: 13)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => widget.form.gender = v!),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: widget.form.contact,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: 'Contact Number',
              isDense: true,
              prefixIcon: Icon(Icons.phone_rounded, color: g.primary, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
