/*
 * splash_screen.dart
 *
 * Animated 3D splash screen shown at app startup. Features a 3D isometric
 * building emblem with sequentially illuminated windows, tilted 3D orbital
 * rings split into back/front depth layers, staggered letter reveal, and a
 * cancellable navigation timer into LoginPage with a Hero transition.
 */

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'api_service.dart';
import 'committee_home.dart';
import 'guard_home.dart';
import 'login_page.dart';
import 'member_home.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _main;
  late final AnimationController _orbit;
  late final AnimationController _pulse;
  Timer? _navTimer;

  late final Animation<double> _arcDraw;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _windowGlow;
  late final List<Animation<double>> _letterFade;
  late final List<Animation<Offset>> _letterSlide;
  late final Animation<double> _tagFade;
  late final Animation<Offset> _tagSlide;
  late final Animation<double> _dotsFade;

  static const _name = 'Griha';

  @override
  void initState() {
    super.initState();

    _main = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    _orbit = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    )..repeat();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _arcDraw = CurvedAnimation(
      parent: _main,
      curve: const Interval(0.0, 0.52, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.25, end: 1.0).animate(
      CurvedAnimation(
        parent: _main,
        curve: const Interval(0.06, 0.58, curve: Curves.elasticOut),
      ),
    );
    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _main,
        curve: const Interval(0.06, 0.30, curve: Curves.easeIn),
      ),
    );
    _windowGlow = CurvedAnimation(
      parent: _main,
      curve: const Interval(0.28, 0.85, curve: Curves.easeInOut),
    );

    _letterFade = List.generate(_name.length, (i) {
      final s = 0.40 + i * 0.055;
      return Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: _main,
          curve: Interval(s, (s + 0.22).clamp(0.0, 1.0), curve: Curves.easeOut),
        ),
      );
    });
    _letterSlide = List.generate(_name.length, (i) {
      final s = 0.40 + i * 0.055;
      return Tween<Offset>(
        begin: const Offset(0, 1.1),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: _main,
          curve: Interval(s, (s + 0.22).clamp(0.0, 1.0), curve: Curves.easeOut),
        ),
      );
    });

    _tagFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _main,
        curve: const Interval(0.74, 0.96, curve: Curves.easeOut),
      ),
    );
    _tagSlide = Tween<Offset>(
      begin: const Offset(0, 0.55),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _main,
        curve: const Interval(0.74, 0.96, curve: Curves.easeOut),
      ),
    );
    _dotsFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _main,
        curve: const Interval(0.86, 1.0, curve: Curves.easeOut),
      ),
    );

    _main.forward();

    final sessionFuture = ApiService.restoreSession();

    _navTimer = Timer(const Duration(milliseconds: 3400), () async {
      MemberCredential? restored;
      try {
        restored = await sessionFuture;
      } catch (_) {}
      if (!mounted) return;
      final Widget target = restored == null
          ? const LoginPage()
          : (restored.isGuard
              ? GuardHome(member: restored)
              : restored.isCommittee
                  ? CommitteeHome(member: restored)
                  : MemberHome(member: restored));
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => target,
          transitionsBuilder: (_, anim, __, child) =>
              FadeTransition(opacity: anim, child: child),
          transitionDuration: const Duration(milliseconds: 650),
        ),
      );
    });
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _main.dispose();
    _orbit.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.primaryDark,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF12062B),
                  AppTheme.primary,
                  AppTheme.primaryLight,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          AnimatedBuilder(
            animation: _orbit,
            builder: (_, __) => CustomPaint(
              painter: _AmbientStarsPainter(phase: _orbit.value * 2 * math.pi),
            ),
          ),
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 2),
                AnimatedBuilder(
                  animation: Listenable.merge([_main, _orbit, _pulse]),
                  builder: (_, __) {
                    final angle = _orbit.value * 2 * math.pi;
                    final gentleY = math.sin(angle) * 0.12;
                    final gentleX = math.cos(angle) * 0.06;
                    final cardMatrix = Matrix4.identity()
                      ..setEntry(3, 2, 0.0012)
                      ..rotateX(gentleX)
                      ..rotateY(gentleY);

                    return SizedBox(
                      width: 244,
                      height: 244,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Back orbital depth layer
                          CustomPaint(
                            size: const Size(244, 244),
                            painter: _Orbital3DPainter(
                              progress: _arcDraw.value,
                              rotation: angle,
                              pulse: _pulse.value,
                              frontLayer: false,
                            ),
                          ),
                          // 3D Isometric building centerpiece
                          Hero(
                            tag: 'griha_logo_hero',
                            child: ScaleTransition(
                              scale: _logoScale,
                              child: FadeTransition(
                                opacity: _logoFade,
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: cardMatrix,
                                  child: Container(
                                    width: 122,
                                    height: 122,
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [Colors.white, Color(0xFFF3EEFF)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.circular(34),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.7),
                                        width: 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppTheme.accent
                                              .withValues(alpha: 0.45),
                                          blurRadius: 34,
                                          spreadRadius: 4,
                                        ),
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.30),
                                          blurRadius: 22,
                                          offset: const Offset(0, 12),
                                        ),
                                      ],
                                    ),
                                    child: CustomPaint(
                                      painter: IsometricBuildingPainter(
                                        glowProgress: _windowGlow.value,
                                        primaryColor: AppTheme.primary,
                                        accentColor: AppTheme.accent,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Front orbital depth layer (passes over the card edges)
                          IgnorePointer(
                            child: CustomPaint(
                              size: const Size(244, 244),
                              painter: _Orbital3DPainter(
                                progress: _arcDraw.value,
                                rotation: angle,
                                pulse: _pulse.value,
                                frontLayer: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 36),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    _name.length,
                    (i) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: FadeTransition(
                        opacity: _letterFade[i],
                        child: SlideTransition(
                          position: _letterSlide[i],
                          child: Text(
                            _name[i],
                            style: AppTheme.display(
                              context,
                              size: 56,
                              color: Colors.white,
                            ).copyWith(height: 1.0, letterSpacing: 1.0),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SlideTransition(
                  position: _tagSlide,
                  child: FadeTransition(
                    opacity: _tagFade,
                    child: Text(
                      'Your Home, Your Community',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 13.5,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
                const Spacer(flex: 2),
                FadeTransition(
                  opacity: _dotsFade,
                  child: const _WaveDots(),
                ),
                const SizedBox(height: 48),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AmbientStarsPainter extends CustomPainter {
  final double phase;
  const _AmbientStarsPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final pts = [
      const Offset(0.15, 0.16),
      const Offset(0.84, 0.14),
      const Offset(0.22, 0.34),
      const Offset(0.78, 0.38),
      const Offset(0.12, 0.72),
      const Offset(0.88, 0.76),
      const Offset(0.48, 0.10),
    ];
    for (int i = 0; i < pts.length; i++) {
      final p = pts[i];
      final twinkle = (math.sin(phase + i * 1.1) + 1) * 0.5;
      canvas.drawCircle(
        Offset(size.width * p.dx, size.height * p.dy),
        1.5 + twinkle * 1.8,
        Paint()
          ..color = (i.isEven ? AppTheme.accent : Colors.white)
              .withValues(alpha: 0.14 + twinkle * 0.28),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientStarsPainter old) => old.phase != phase;
}

/// Projects two 3D tilted orbital rings with front/back occlusion splits.
class _Orbital3DPainter extends CustomPainter {
  final double progress;
  final double rotation;
  final double pulse;
  final bool frontLayer;

  const _Orbital3DPainter({
    required this.progress,
    required this.rotation,
    required this.pulse,
    required this.frontLayer,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.01) return;
    final center = Offset(size.width / 2, size.height / 2);

    if (!frontLayer) {
      final glowPaint = Paint()
        ..color = AppTheme.accent
            .withValues(alpha: (0.07 + pulse * 0.10) * progress)
        ..style = PaintingStyle.fill
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
      canvas.drawCircle(center, 78 + pulse * 14, glowPaint);
    }

    _drawTiltedOrbit(
      canvas: canvas,
      center: center,
      radiusX: 102,
      radiusY: 42,
      tiltZ: -0.45,
      orbitAngle: rotation,
      color: AppTheme.accent,
      strokeWidth: 2.4,
      dotCount: 3,
    );

    _drawTiltedOrbit(
      canvas: canvas,
      center: center,
      radiusX: 108,
      radiusY: 36,
      tiltZ: 0.62,
      orbitAngle: -rotation * 1.15,
      color: Colors.white,
      strokeWidth: 1.5,
      dotCount: 2,
    );
  }

  void _drawTiltedOrbit({
    required Canvas canvas,
    required Offset center,
    required double radiusX,
    required double radiusY,
    required double tiltZ,
    required double orbitAngle,
    required Color color,
    required double strokeWidth,
    required int dotCount,
  }) {
    const steps = 64;
    final cosZ = math.cos(tiltZ);
    final sinZ = math.sin(tiltZ);

    Offset project(double theta) {
      final x = radiusX * math.cos(theta) * progress;
      final y = radiusY * math.sin(theta) * progress;
      return Offset(
        center.dx + x * cosZ - y * sinZ,
        center.dy + x * sinZ + y * cosZ,
      );
    }

    for (int i = 0; i < steps; i++) {
      final t1 = (i / steps) * math.pi * 2;
      final t2 = ((i + 1) / steps) * math.pi * 2;
      final mid = (t1 + t2) / 2;
      final isFront = math.sin(mid) >= 0;
      if (isFront != frontLayer) continue;

      final p1 = project(t1);
      final p2 = project(t2);
      final depthAlpha = isFront ? 0.80 : 0.20;
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = color.withValues(alpha: depthAlpha * progress)
          ..strokeWidth = isFront ? strokeWidth : strokeWidth * 0.72
          ..strokeCap = StrokeCap.round,
      );
    }

    for (int d = 0; d < dotCount; d++) {
      final theta = orbitAngle + d * (math.pi * 2 / dotCount);
      final isFront = math.sin(theta) >= 0;
      if (isFront != frontLayer) continue;
      final pos = project(theta);
      canvas.drawCircle(
        pos,
        (isFront ? 4.2 : 2.8) * progress,
        Paint()..color = color.withValues(alpha: (isFront ? 0.95 : 0.4) * progress),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Orbital3DPainter old) =>
      old.progress != progress ||
      old.rotation != rotation ||
      old.pulse != pulse ||
      old.frontLayer != frontLayer;
}

class _WaveDots extends StatefulWidget {
  const _WaveDots();

  @override
  State<_WaveDots> createState() => _WaveDotsState();
}

class _WaveDotsState extends State<_WaveDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final phase = i / 3.0;
          final t = (_c.value + phase) % 1.0;
          final scale = math.sin(t * math.pi) * 0.65 + 0.35;
          return Padding(
            padding: EdgeInsets.only(right: i < 2 ? 9.0 : 0),
            child: Transform.scale(
              scale: scale,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == 1
                      ? AppTheme.accent
                      : Colors.white.withValues(alpha: 0.78),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
