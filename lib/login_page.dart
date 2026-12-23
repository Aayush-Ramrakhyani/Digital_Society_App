/*
 * login_page.dart
 *
 * Login screen for residents and committee members. Features a 3D parallax
 * architectural skyline backdrop, Hero isometric building emblem, a 3D wobble
 * animation on invalid credentials, and a 3D FlipCard3D revealing helpful
 * society onboarding guidance on its back face.
 */

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'member_home.dart';
import 'committee_home.dart';
import 'guard_home.dart';
import 'widgets/griha_widgets.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with TickerProviderStateMixin {
  final _housenoCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  bool _showHelpBack = false;
  String? _error;

  Offset _parallax = Offset.zero;
  late final AnimationController _anim;
  late final AnimationController _drift;
  late final AnimationController _shake;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _drift = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat(reverse: true);
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );

    _fade = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _anim, curve: Curves.easeOut),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));

    _anim.forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    _drift.dispose();
    _shake.dispose();
    _housenoCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _triggerErrorWobble(String message) {
    HapticFeedback.lightImpact();
    setState(() => _error = message);
    _shake.forward(from: 0);
  }

  Future<void> _login() async {
    final houseno = _housenoCtrl.text.trim().toUpperCase();
    final password = _passwordCtrl.text.trim();
    if (houseno.isEmpty || password.isEmpty) {
      _triggerErrorWobble('Please enter your house number and password.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final MemberCredential member = await ApiService.login(houseno, password);
      if (!mounted) return;
      setState(() => _loading = false);
      HapticFeedback.mediumImpact();
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => member.isGuard
              ? GuardHome(member: member)
              : member.isCommittee
                  ? CommitteeHome(member: member)
                  : MemberHome(member: member),
          transitionsBuilder: (_, anim, __, child) =>
              FadeTransition(opacity: anim, child: child),
          transitionDuration: const Duration(milliseconds: 420),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _triggerErrorWobble(ApiService.friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Scaffold(
      body: Listener(
        onPointerMove: (e) {
          final size = MediaQuery.of(context).size;
          setState(() {
            _parallax = Offset(
              ((e.position.dx / size.width) - 0.5) * 2.0,
              ((e.position.dy / size.height) - 0.5) * 2.0,
            );
          });
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(decoration: g.headerDecoration),
            // 3D parallax residential skyline backdrop
            AnimatedBuilder(
              animation: _drift,
              builder: (_, __) => CustomPaint(
                painter: _ParallaxSkylinePainter(
                  drift: _drift.value,
                  parallax: _parallax,
                  accent: g.accent,
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.verified_user_rounded,
                                  color: Colors.white, size: 14),
                              SizedBox(width: 6),
                              Text(
                                'GRIHA SOCIETY PORTAL',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.9,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Configure server URL',
                          icon: const Icon(Icons.dns_rounded, color: Colors.white),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final changed = await showServerUrlDialog(context);
                            if (!mounted || changed != true) return;
                            setState(() => _error = null);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('Server: ${ApiService.baseUrl}'),
                              ),
                            );
                          },
                        ),
                        const ThemeToggleButton(),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        children: [
                          const SizedBox(height: 16),
                          FadeTransition(
                            opacity: _fade,
                            child: Column(
                              children: [
                                Hero(
                                  tag: 'griha_logo_hero',
                                  child: Tilt3DCard(
                                    maxTilt: 0.22,
                                    borderRadius: BorderRadius.circular(28),
                                    child: Container(
                                      width: 96,
                                      height: 96,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            Colors.white,
                                            Color(0xFFF3F6F1)
                                          ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        borderRadius: BorderRadius.circular(28),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.28),
                                            blurRadius: 22,
                                            offset: const Offset(0, 10),
                                          ),
                                        ],
                                      ),
                                      child: CustomPaint(
                                        painter: IsometricBuildingPainter(
                                          primaryColor: g.primary,
                                          accentColor: g.accent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Griha',
                                  style: AppTheme.display(
                                    context,
                                    size: 32,
                                    color: Colors.white,
                                  ).copyWith(letterSpacing: 0.8),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Your smart community gateway',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.8),
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 28),
                          SlideTransition(
                            position: _slide,
                            child: FadeTransition(
                              opacity: _fade,
                              child: AnimatedBuilder(
                                animation: _shake,
                                builder: (_, child) {
                                  final t = _shake.value;
                                  final decay = 1.0 - t;
                                  final wave = math.sin(t * math.pi * 5);
                                  final matrix = Matrix4.identity()
                                    ..setEntry(3, 2, 0.001)
                                    ..translateByDouble(
                                        wave * 10.0 * decay, 0.0, 0.0, 1.0)
                                    ..rotateY(wave * 0.05 * decay);
                                  return Transform(
                                    alignment: Alignment.center,
                                    transform: matrix,
                                    child: child,
                                  );
                                },
                                child: FlipCard3D(
                                  isFlipped: _showHelpBack,
                                  tapToFlip: false,
                                  front: _buildFrontSignInCard(context),
                                  back: _buildBackHelpCard(context),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          FadeTransition(
                            opacity: _fade,
                            child: Text(
                              '© ${DateTime.now().year} Griha · Housing Society Platform',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.65),
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFrontSignInCard(BuildContext context) {
    final g = context.griha;
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: g.surfaceBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sign In',
                      style: AppTheme.display(context, size: 24),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Enter your household credentials',
                      style: TextStyle(fontSize: 13, color: g.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sign-in guide',
                onPressed: () => setState(() => _showHelpBack = true),
                icon: Icon(Icons.help_outline_rounded, color: g.primary),
              ),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _housenoCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'House Number',
              hintText: 'e.g. A101',
              prefixIcon: Icon(Icons.home_rounded, color: g.primary),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _passwordCtrl,
            obscureText: _obscure,
            onSubmitted: (_) => _login(),
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: Icon(Icons.lock_rounded, color: g.primary),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  color: g.textSecondary,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: g.dangerBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: g.danger.withValues(alpha: 0.28)),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_rounded, color: g.danger, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(color: g.danger, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [g.primary, g.primaryLight],
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: g.primary.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: _loading ? null : _login,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                ),
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Sign In'),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded, size: 18),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: () => setState(() => _showHelpBack = true),
              icon: Icon(Icons.flip_to_back_rounded,
                  size: 16, color: g.textSecondary),
              label: Text(
                'Need help signing in?',
                style: TextStyle(fontSize: 12, color: g.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackHelpCard(BuildContext context) {
    final g = context.griha;
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: g.surfaceBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: g.infoBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.support_agent_rounded, color: g.info),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Access Guide',
                  style: AppTheme.display(context, size: 20),
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _showHelpBack = false),
                icon: Icon(Icons.close_rounded, color: g.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _GuideItem(
            icon: Icons.home_rounded,
            color: g.primary,
            title: 'Residents',
            body:
                'Sign in using the flat / house number registered by your society (for example, A101) and the family password.',
          ),
          const SizedBox(height: 12),
          _GuideItem(
            icon: Icons.admin_panel_settings_rounded,
            color: g.accent,
            title: 'Committee Office-Bearers',
            body:
                '• Chairman (C001): Full society oversight, approvals & role appointments\n'
                '• Secretary (S001): Members, notices, complaints & document vault\n'
                '• Treasurer (T001): Dues, late penalties, expenses & audit reports\n'
                '• Joint Secretary (J001): Community hub, notices & grievances\n'
                '• Facility Head (F001): Assets & AMCs, gate, staff & complaints',
          ),
          const SizedBox(height: 12),
          _GuideItem(
            icon: Icons.lock_reset_rounded,
            color: g.info,
            title: 'Forgot Password?',
            body:
                'Contact your society Secretary to reset or verify your household login credentials.',
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => setState(() => _showHelpBack = false),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Back to Sign In'),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;

  const _GuideItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: TextStyle(
                  fontSize: 12,
                  color: g.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Multi-layer architectural skyline with parallax shift and softly lit windows.
class _ParallaxSkylinePainter extends CustomPainter {
  final double drift;
  final Offset parallax;
  final Color accent;

  const _ParallaxSkylinePainter({
    required this.drift,
    required this.parallax,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final shiftFarX = parallax.dx * 10 + (drift - 0.5) * 14;
    final shiftNearX = parallax.dx * 22 + (drift - 0.5) * 26;
    final shiftY = parallax.dy * 8;

    // Back layer silhouettes
    final farBuildings = [
      const Rect.fromLTWH(-0.04, 0.62, 0.18, 0.42),
      const Rect.fromLTWH(0.16, 0.54, 0.20, 0.50),
      const Rect.fromLTWH(0.42, 0.60, 0.19, 0.44),
      const Rect.fromLTWH(0.65, 0.52, 0.20, 0.52),
      const Rect.fromLTWH(0.84, 0.61, 0.20, 0.43),
    ];

    final farPaint = Paint()..color = Colors.white.withValues(alpha: 0.05);
    for (final b in farBuildings) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            b.left * size.width + shiftFarX,
            b.top * size.height + shiftY * 0.6,
            b.width * size.width,
            b.height * size.height,
          ),
          const Radius.circular(8),
        ),
        farPaint,
      );
    }

    // Foreground silhouettes with subtle lit windows
    final nearBuildings = [
      const Rect.fromLTWH(-0.02, 0.72, 0.22, 0.34),
      const Rect.fromLTWH(0.24, 0.68, 0.17, 0.38),
      const Rect.fromLTWH(0.56, 0.66, 0.21, 0.40),
      const Rect.fromLTWH(0.79, 0.73, 0.24, 0.33),
    ];

    final nearPaint = Paint()..color = Colors.black.withValues(alpha: 0.16);
    final winPaint = Paint()..color = accent.withValues(alpha: 0.24);

    for (int i = 0; i < nearBuildings.length; i++) {
      final b = nearBuildings[i];
      final rect = Rect.fromLTWH(
        b.left * size.width + shiftNearX,
        b.top * size.height + shiftY,
        b.width * size.width,
        b.height * size.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        nearPaint,
      );

      for (int r = 0; r < 3; r++) {
        for (int c = 0; c < 2; c++) {
          if ((r + c + i).isEven) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(
                  rect.left + 12 + c * 18,
                  rect.top + 16 + r * 20,
                  8,
                  10,
                ),
                const Radius.circular(2),
              ),
              winPaint,
            );
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ParallaxSkylinePainter old) =>
      old.drift != drift || old.parallax != parallax;
}
