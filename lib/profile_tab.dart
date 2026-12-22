/*
 * profile_tab.dart
 *
 * Resident profile featuring an interactive 3D tilt-and-flip Resident Pass
 * (with a deterministic Digital Gate-Pass QR matrix on the back), family
 * member cards with tap-to-call actions via url_launcher, and a quick
 * outstanding-dues shortcut to the Dues tab.
 */

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class ProfileTab extends StatefulWidget {
  final MemberCredential member;
  final VoidCallback? onOpenDues;

  const ProfileTab({
    super.key,
    required this.member,
    this.onOpenDues,
  });

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  List<FamilyMember> _family = [];
  List<Maintenance> _maintenance = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getMemberDetails(widget.member.houseno),
        ApiService.getMemberMaintenance(widget.member.houseno),
      ]);
      final details = results[0] as MemberWithFamily;
      if (mounted) {
        setState(() {
          _family = details.family;
          _maintenance = results[1] as List<Maintenance>;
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

  Future<void> _callMember(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final pendingCount =
        _maintenance.where((m) => m.status != 'Paid').length;
    final pendingAmt = _maintenance
        .where((m) => m.status != 'Paid')
        .fold<double>(0, (sum, m) => sum + m.amount);

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
        children: [
          // 3D Tilt + Tap-to-Flip Resident Pass
          Tilt3DCard(
            maxTilt: 0.16,
            borderRadius: BorderRadius.circular(24),
            child: FlipCard3D(
              front: _ResidentPassFront(
                member: widget.member,
                familyCount: _family.length,
              ),
              back: _ResidentPassBack(member: widget.member),
            ),
          ),
          const SizedBox(height: 18),

          // Quick Dues Summary Shortcut
          if (widget.onOpenDues != null)
            Entrance3D(
              index: 0,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: widget.onOpenDues,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: g.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: pendingCount > 0
                          ? g.danger.withValues(alpha: 0.35)
                          : g.success.withValues(alpha: 0.35),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: g.cardShadow,
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: pendingCount > 0 ? g.dangerBg : g.successBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.account_balance_wallet_rounded,
                          color: pendingCount > 0 ? g.danger : g.success,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pendingCount > 0
                                  ? 'Pending Maintenance: ₹${pendingAmt.toStringAsFixed(0)}'
                                  : 'Maintenance Up to Date',
                              style: AppTheme.tabular(
                                TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: g.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              pendingCount > 0
                                  ? '$pendingCount due bill${pendingCount == 1 ? '' : 's'} · Tap to pay'
                                  : 'Tap to inspect digital payment receipts',
                              style: TextStyle(
                                fontSize: 12,
                                color: g.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: g.primary),
                    ],
                  ),
                ),
              ),
            ),

          const SizedBox(height: 22),
          Row(
            children: [
              Icon(Icons.family_restroom_rounded, color: g.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                'Family Members',
                style: AppTheme.display(context, size: 17),
              ),
              const Spacer(),
              Text(
                '${_family.length} registered',
                style: TextStyle(fontSize: 12, color: g.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (_loading)
            const GrihaShimmerList(
              itemCount: 3,
              cardHeight: 82,
              shrinkWrap: true,
            )
          else if (_error != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: g.dangerBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: g.danger.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud_off_rounded, color: g.danger),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(color: g.danger, fontSize: 13),
                    ),
                  ),
                  TextButton(onPressed: _loadAll, child: const Text('Retry')),
                ],
              ),
            )
          else if (_family.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: g.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: g.surfaceBorder),
              ),
              child: Text(
                'No family members registered yet. Contact the society committee to add members.',
                style: TextStyle(color: g.textSecondary, fontSize: 13),
              ),
            )
          else
            ...List.generate(
              _family.length,
              (i) => Entrance3D(
                index: i + 1,
                child: _FamilyCard(
                  member: _family[i],
                  onCall: _family[i].contactno.isNotEmpty
                      ? () => _callMember(_family[i].contactno)
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ResidentPassFront extends StatelessWidget {
  final MemberCredential member;
  final int familyCount;

  const _ResidentPassFront({
    required this.member,
    required this.familyCount,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: g.memberCardColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: g.primary.withValues(alpha: 0.34),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: g.accent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'RESIDENT PASS',
                  style: TextStyle(
                    color: Color(0xFF18083B),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  Icon(
                    Icons.flip_to_back_rounded,
                    size: 14,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Tap to flip',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: CustomPaint(
                  painter: IsometricBuildingPainter(
                    primaryColor: g.primaryDark,
                    accentColor: g.accent,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.familyname,
                      style: AppTheme.display(
                        context,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'House ${member.houseno} · $familyCount member${familyCount == 1 ? '' : 's'}',
                      style: AppTheme.tabular(
                        TextStyle(
                          color: Colors.white.withValues(alpha: 0.84),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResidentPassBack extends StatelessWidget {
  final MemberCredential member;
  const _ResidentPassBack({required this.member});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: g.committeeCardColors,
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        boxShadow: [
          BoxShadow(
            color: g.primary.withValues(alpha: 0.34),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 88,
            height: 88,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: CustomPaint(
              painter: GatePassQrPainter(
                seedText: '${member.houseno}-${member.familyname}',
                color: const Color(0xFF18083B),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DIGITAL GATE PASS',
                  style: TextStyle(
                    color: g.accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Unit ${member.houseno}',
                  style: AppTheme.tabular(
                    AppTheme.display(context, size: 20, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Verified resident pass for ${member.familyname}. Tap to flip back.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FamilyCard extends StatelessWidget {
  final FamilyMember member;
  final VoidCallback? onCall;

  const _FamilyCard({required this.member, this.onCall});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final isFemale = member.gender.toLowerCase() == 'female';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: g.surfaceBorder),
        boxShadow: [
          BoxShadow(
            color: g.cardShadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: (isFemale ? g.accent : g.primary).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isFemale ? Icons.face_3_rounded : Icons.face_rounded,
              color: isFemale ? g.accent : g.primary,
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    color: g.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${member.age} yrs · ${member.gender}',
                  style: TextStyle(fontSize: 12, color: g.textSecondary),
                ),
              ],
            ),
          ),
          if (member.contactno.isNotEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onCall,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: g.successBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.call_rounded, size: 14, color: g.success),
                    const SizedBox(width: 5),
                    Text(
                      member.contactno,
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
        ],
      ),
    );
  }
}
