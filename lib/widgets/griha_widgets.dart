/*
 * griha_widgets.dart
 *
 * Shared UI primitives, 3D perspective components, custom painters,
 * shimmer loaders, and search/navigation chrome used across Griha.
 */

import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api_service.dart';
import '../models.dart';
import '../theme.dart';

// ── Theme Toggle Button ──────────────────────────────────────────────────────

class ThemeToggleButton extends StatelessWidget {
  final Color iconColor;
  const ThemeToggleButton({super.key, this.iconColor = Colors.white});

  @override
  Widget build(BuildContext context) {
    final controller = ThemeScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    final isDark = context.isDarkMode;
    return IconButton(
      tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
      onPressed: () {
        HapticFeedback.selectionClick();
        controller.toggle();
      },
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        transitionBuilder: (child, anim) => RotationTransition(
          turns: Tween<double>(begin: 0.75, end: 1.0).animate(anim),
          child: FadeTransition(opacity: anim, child: child),
        ),
        child: Icon(
          isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          key: ValueKey(isDark),
          color: iconColor,
        ),
      ),
    );
  }
}

// ── Interactive 3D Perspective Tilt Card ─────────────────────────────────────

/// Tilts its child smoothly in 3D space on pointer move or desktop hover
/// without intercepting vertical scroll gestures inside ListViews.
class Tilt3DCard extends StatefulWidget {
  final Widget child;
  final double maxTilt;
  final BorderRadius borderRadius;
  final bool showSpecularSheen;
  final VoidCallback? onTap;

  const Tilt3DCard({
    super.key,
    required this.child,
    this.maxTilt = 0.14,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.showSpecularSheen = true,
    this.onTap,
  });

  @override
  State<Tilt3DCard> createState() => _Tilt3DCardState();
}

class _Tilt3DCardState extends State<Tilt3DCard>
    with SingleTickerProviderStateMixin {
  Offset _targetTilt = Offset.zero;
  Offset _currentTilt = Offset.zero;
  late final AnimationController _spring;

  @override
  void initState() {
    super.initState();
    _spring = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(() {
        setState(() {
          _currentTilt = Offset.lerp(_currentTilt, _targetTilt, _spring.value) ??
              Offset.zero;
        });
      });
  }

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  void _updateFromLocal(Offset local, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final dx = ((local.dx / size.width) - 0.5) * 2.0;
    final dy = ((local.dy / size.height) - 0.5) * 2.0;
    setState(() {
      _targetTilt = Offset(
        (-dy).clamp(-1.0, 1.0) * widget.maxTilt,
        dx.clamp(-1.0, 1.0) * widget.maxTilt,
      );
      _currentTilt = Offset.lerp(_currentTilt, _targetTilt, 0.45)!;
    });
  }

  void _resetTilt() {
    _targetTilt = Offset.zero;
    _spring.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(_currentTilt.dx)
      ..rotateY(_currentTilt.dy);

    final sheenOffset = Alignment(
      (_currentTilt.dy / widget.maxTilt).clamp(-1.0, 1.0),
      (-_currentTilt.dx / widget.maxTilt).clamp(-1.0, 1.0),
    );

    return LayoutBuilder(
      builder: (context, constraints) => MouseRegion(
        onHover: (e) {
          final box = context.findRenderObject() as RenderBox?;
          if (box != null) _updateFromLocal(e.localPosition, box.size);
        },
        onExit: (_) => _resetTilt(),
        child: Listener(
          onPointerMove: (e) {
            final box = context.findRenderObject() as RenderBox?;
            if (box != null) _updateFromLocal(e.localPosition, box.size);
          },
          onPointerUp: (_) => _resetTilt(),
          onPointerCancel: (_) => _resetTilt(),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Transform(
              alignment: Alignment.center,
              transform: matrix,
              child: ClipRRect(
                borderRadius: widget.borderRadius,
                child: Stack(
                  children: [
                    widget.child,
                    if (widget.showSpecularSheen)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 160),
                            opacity: _currentTilt.distance > 0.01 ? 0.18 : 0.04,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: sheenOffset,
                                  radius: 1.15,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.75),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── True 3D Flip Card (Y-axis 180° rotation) ─────────────────────────────────

class FlipCard3D extends StatefulWidget {
  final Widget front;
  final Widget back;
  final bool? isFlipped;
  final VoidCallback? onFlip;
  final bool tapToFlip;
  final Duration duration;

  const FlipCard3D({
    super.key,
    required this.front,
    required this.back,
    this.isFlipped,
    this.onFlip,
    this.tapToFlip = true,
    this.duration = const Duration(milliseconds: 560),
  });

  @override
  State<FlipCard3D> createState() => _FlipCard3DState();
}

class _FlipCard3DState extends State<FlipCard3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;
  bool _internalFlipped = false;

  bool get _effectiveFlipped => widget.isFlipped ?? _internalFlipped;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOutBack);
    if (_effectiveFlipped) _ctrl.value = 1.0;
  }

  @override
  void didUpdateWidget(covariant FlipCard3D oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFlipped != null && widget.isFlipped != oldWidget.isFlipped) {
      if (widget.isFlipped!) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _handleTap() {
    HapticFeedback.selectionClick();
    if (widget.onFlip != null) {
      widget.onFlip!();
    } else if (widget.tapToFlip) {
      setState(() => _internalFlipped = !_internalFlipped);
      if (_internalFlipped) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: (widget.tapToFlip || widget.onFlip != null) ? _handleTap : null,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (_, __) {
          final angle = _anim.value * math.pi;
          final showBack = angle > (math.pi / 2);
          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(angle);

          return Transform(
            alignment: Alignment.center,
            transform: matrix,
            child: showBack
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: widget.back,
                  )
                : widget.front,
          );
        },
      ),
    );
  }
}

// ── Staggered 3D Entrance Animation ──────────────────────────────────────────

/// Unfolds a card smoothly in 3D space (subtle X-rotation + slide + fade)
/// using a Ticker-based AnimationController so no async Timers are left pending.
class Entrance3D extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration duration;

  const Entrance3D({
    super.key,
    required this.child,
    this.index = 0,
    this.duration = const Duration(milliseconds: 520),
  });

  @override
  State<Entrance3D> createState() => _Entrance3DState();
}

class _Entrance3DState extends State<Entrance3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    final staggerMs = (widget.index.clamp(0, 8) * 45);
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.duration + Duration(milliseconds: staggerMs),
    );
    final startFrac =
        staggerMs / (widget.duration.inMilliseconds + staggerMs);
    _curve = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(startFrac.clamp(0.0, 0.7), 1.0, curve: Curves.easeOutCubic),
    );
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (_, child) {
        final t = _curve.value;
        final rotX = (1.0 - t) * 0.24;
        final dy = (1.0 - t) * 18.0;
        final matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.001)
          ..translateByDouble(0.0, dy, 0.0, 1.0)
          ..rotateX(rotX);

        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.topCenter,
            transform: matrix,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

// ── 3D Isometric Apartment Building Painter ──────────────────────────────────

class IsometricBuildingPainter extends CustomPainter {
  final double glowProgress;
  final Color primaryColor;
  final Color accentColor;
  final Color wallLight;
  final Color wallShade;
  final Color roofColor;

  const IsometricBuildingPainter({
    this.glowProgress = 1.0,
    this.primaryColor = const Color(0xFF4C1D95),
    this.accentColor = const Color(0xFFF59E0B),
    this.wallLight = const Color(0xFFF3EEFF),
    this.wallShade = const Color(0xFFD6CBF2),
    this.roofColor = const Color(0xFFFFFFFF),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;
    final baseY = h * 0.88;
    final halfW = w * 0.28;
    final isoDrop = h * 0.11;
    final towerH = h * 0.54;

    // Ground soft shadow
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, baseY + 3),
        width: w * 0.72,
        height: h * 0.11,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Left sunlit facade
    final leftWall = Path()
      ..moveTo(cx, baseY)
      ..lineTo(cx - halfW, baseY - isoDrop)
      ..lineTo(cx - halfW, baseY - isoDrop - towerH)
      ..lineTo(cx, baseY - towerH)
      ..close();
    canvas.drawPath(leftWall, Paint()..color = wallLight);

    // Right shaded facade
    final rightWall = Path()
      ..moveTo(cx, baseY)
      ..lineTo(cx + halfW, baseY - isoDrop)
      ..lineTo(cx + halfW, baseY - isoDrop - towerH)
      ..lineTo(cx, baseY - towerH)
      ..close();
    canvas.drawPath(rightWall, Paint()..color = wallShade);

    // Roof diamond
    final roof = Path()
      ..moveTo(cx, baseY - towerH)
      ..lineTo(cx - halfW, baseY - isoDrop - towerH)
      ..lineTo(cx, baseY - isoDrop * 2 - towerH)
      ..lineTo(cx + halfW, baseY - isoDrop - towerH)
      ..close();
    canvas.drawPath(roof, Paint()..color = roofColor);

    // Roof terrace accent edge
    canvas.drawPath(
      roof,
      Paint()
        ..color = primaryColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Penthouse / water tank cap on roof
    final capBase = baseY - isoDrop - towerH;
    final capW = halfW * 0.38;
    final capDrop = isoDrop * 0.42;
    final capH = h * 0.08;
    final capLeft = Path()
      ..moveTo(cx, capBase)
      ..lineTo(cx - capW, capBase - capDrop)
      ..lineTo(cx - capW, capBase - capDrop - capH)
      ..lineTo(cx, capBase - capH)
      ..close();
    final capRight = Path()
      ..moveTo(cx, capBase)
      ..lineTo(cx + capW, capBase - capDrop)
      ..lineTo(cx + capW, capBase - capDrop - capH)
      ..lineTo(cx, capBase - capH)
      ..close();
    final capTop = Path()
      ..moveTo(cx, capBase - capH)
      ..lineTo(cx - capW, capBase - capDrop - capH)
      ..lineTo(cx, capBase - capDrop * 2 - capH)
      ..lineTo(cx + capW, capBase - capDrop - capH)
      ..close();
    canvas.drawPath(capLeft, Paint()..color = primaryColor.withValues(alpha: 0.8));
    canvas.drawPath(capRight, Paint()..color = primaryColor);
    canvas.drawPath(capTop, Paint()..color = accentColor);

    // Sequentially lit isometric windows on both faces
    const rows = 4;
    const cols = 2;
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final idx = r * cols + c;
        final threshold = idx / (rows * cols);
        final lit = ((glowProgress - threshold) * 3.0).clamp(0.0, 1.0);
        final winPaint = Paint()
          ..color = Color.lerp(
            primaryColor.withValues(alpha: 0.25),
            accentColor,
            lit,
          )!;

        // Left wall window
        final lt = 0.25 + c * 0.42;
        final vy = baseY - towerH * (0.24 + r * 0.19);
        final lx = cx - halfW * lt;
        final ly = vy - isoDrop * lt;
        final winW = halfW * 0.22;
        final winH = towerH * 0.10;
        final lWin = Path()
          ..moveTo(lx, ly)
          ..lineTo(lx - winW, ly - isoDrop * 0.22)
          ..lineTo(lx - winW, ly - isoDrop * 0.22 - winH)
          ..lineTo(lx, ly - winH)
          ..close();
        canvas.drawPath(lWin, winPaint);

        // Right wall window
        final rx = cx + halfW * lt;
        final ry = vy - isoDrop * lt;
        final rWin = Path()
          ..moveTo(rx, ry)
          ..lineTo(rx + winW, ry - isoDrop * 0.22)
          ..lineTo(rx + winW, ry - isoDrop * 0.22 - winH)
          ..lineTo(rx, ry - winH)
          ..close();
        canvas.drawPath(
          rWin,
          Paint()
            ..color = Color.lerp(
              primaryColor.withValues(alpha: 0.35),
              accentColor.withValues(alpha: 0.82),
              lit,
            )!,
        );
      }
    }

    // Main arched doorway on left front base
    final doorW = halfW * 0.32;
    final doorH = towerH * 0.17;
    final door = Path()
      ..moveTo(cx - halfW * 0.30, baseY - isoDrop * 0.30)
      ..lineTo(cx - halfW * 0.30 - doorW, baseY - isoDrop * 0.30 - isoDrop * 0.32)
      ..lineTo(
        cx - halfW * 0.30 - doorW,
        baseY - isoDrop * 0.30 - isoDrop * 0.32 - doorH,
      )
      ..lineTo(cx - halfW * 0.30, baseY - isoDrop * 0.30 - doorH)
      ..close();
    canvas.drawPath(door, Paint()..color = primaryColor);
  }

  @override
  bool shouldRepaint(covariant IsometricBuildingPainter old) =>
      old.glowProgress != glowProgress ||
      old.primaryColor != primaryColor ||
      old.accentColor != accentColor;
}

// ── 3D Extruded Radial Progress Gauge ────────────────────────────────────────

class Radial3DGauge extends StatelessWidget {
  final double progress; // 0.0 to 1.0
  final String centerValue;
  final String centerLabel;
  final Color color;
  final Color? trackColor;
  final double size;

  const Radial3DGauge({
    super.key,
    required this.progress,
    required this.centerValue,
    required this.centerLabel,
    required this.color,
    this.trackColor,
    this.size = 96,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: progress.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, val, __) => SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size(size, size),
              painter: _Radial3DPainter(
                progress: val,
                color: color,
                trackColor: trackColor ?? g.divider,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  centerValue,
                  style: AppTheme.tabular(
                    AppTheme.display(
                      context,
                      size: size * 0.21,
                      color: g.textPrimary,
                    ),
                  ),
                ),
                Text(
                  centerLabel,
                  style: TextStyle(
                    fontSize: size * 0.105,
                    color: g.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Radial3DPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  const _Radial3DPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.115;
    final radius = (size.width - stroke) / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Extruded shadow track beneath
    canvas.drawArc(
      rect.shift(const Offset(0, 3)),
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // Recessed base ring
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    if (progress > 0.005) {
      final sweep = math.pi * 2 * progress;
      const start = -math.pi / 2;

      // Soft colored glow behind active arc
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = color.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke + 4
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );

      // Glossy foreground arc
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..shader = SweepGradient(
            startAngle: start,
            endAngle: start + math.pi * 2,
            colors: [
              color.withValues(alpha: 0.78),
              color,
              Color.lerp(color, Colors.white, 0.25)!,
            ],
            transform: const GradientRotation(-math.pi / 2),
          ).createShader(rect)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Radial3DPainter old) =>
      old.progress != progress || old.color != color;
}

// ── Deterministic Gate-Pass QR Painter ───────────────────────────────────────

class GatePassQrPainter extends CustomPainter {
  final String seedText;
  final Color color;

  const GatePassQrPainter({required this.seedText, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 11;
    final cell = size.width / grid;
    final paint = Paint()..color = color;
    final hash = seedText.codeUnits.fold<int>(17, (acc, c) => (acc * 31 + c) & 0x7FFFFFFF);

    bool isFinder(int r, int c) {
      final topLeft = r < 3 && c < 3;
      final topRight = r < 3 && c >= grid - 3;
      final bottomLeft = r >= grid - 3 && c < 3;
      return topLeft || topRight || bottomLeft;
    }

    for (int r = 0; r < grid; r++) {
      for (int c = 0; c < grid; c++) {
        bool fill;
        if (isFinder(r, c)) {
          final lr = r < 3 ? r : r - (grid - 3);
          final lc = c < 3 ? c : c - (grid - 3);
          fill = lr == 0 || lr == 2 || lc == 0 || lc == 2 || (lr == 1 && lc == 1);
        } else {
          final bit = ((hash >> ((r * grid + c) % 29)) ^ (r * 7 + c * 13)) & 1;
          fill = bit == 1;
        }
        if (fill) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(c * cell + 0.8, r * cell + 0.8, cell - 1.6, cell - 1.6),
              const Radius.circular(1.6),
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant GatePassQrPainter old) =>
      old.seedText != seedText || old.color != color;
}

// ── Shimmer Skeleton Loaders ─────────────────────────────────────────────────

class GrihaShimmerList extends StatefulWidget {
  final int itemCount;
  final double cardHeight;
  final bool shrinkWrap;

  const GrihaShimmerList({
    super.key,
    this.itemCount = 4,
    this.cardHeight = 112,
    this.shrinkWrap = false,
  });

  @override
  State<GrihaShimmerList> createState() => _GrihaShimmerListState();
}

class _GrihaShimmerListState extends State<GrihaShimmerList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final baseColor = g.surfaceBorder.withValues(alpha: 0.45);
    final highlightColor = g.surfaceElevated;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final slide = _ctrl.value * 2 - 1;
        return ListView.builder(
          shrinkWrap: widget.shrinkWrap,
          physics: widget.shrinkWrap
              ? const NeverScrollableScrollPhysics()
              : null,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          itemCount: widget.itemCount,
          itemBuilder: (_, __) => Container(
            height: widget.cardHeight,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: g.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: g.surfaceBorder),
            ),
            child: ShaderMask(
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment(-1.0 + slide, -0.3),
                end: Alignment(1.0 + slide, 0.3),
                colors: [baseColor, highlightColor, baseColor],
              ).createShader(rect),
              blendMode: BlendMode.srcATop,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: baseColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          color: baseColor,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(width: 32),
                  ]),
                  const SizedBox(height: 14),
                  Container(
                    height: 11,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: baseColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 11,
                    width: 160,
                    decoration: BoxDecoration(
                      color: baseColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Unified Search & Filter Header ───────────────────────────────────────────

class GrihaSearchHeader extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final List<String>? filters;
  final String? selectedFilter;
  final ValueChanged<String>? onFilterSelected;
  final String Function(String filter)? filterLabelBuilder;
  final Widget? topContent;
  final Widget? trailingAction;

  const GrihaSearchHeader({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.filters,
    this.selectedFilter,
    this.onFilterSelected,
    this.filterLabelBuilder,
    this.topContent,
    this.trailingAction,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Container(
      decoration: BoxDecoration(
        color: g.surface,
        border: Border(bottom: BorderSide(color: g.surfaceBorder)),
        boxShadow: [
          BoxShadow(
            color: g.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        (filters != null && filters!.isNotEmpty) ? 12 : 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (topContent != null) ...[
            topContent!,
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (_, val, __) => TextField(
                    controller: controller,
                    onChanged: onChanged,
                    decoration: InputDecoration(
                      hintText: hintText,
                      isDense: true,
                      filled: true,
                      fillColor: g.background,
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: g.textSecondary,
                        size: 20,
                      ),
                      suffixIcon: val.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: Icon(
                                Icons.close_rounded,
                                color: g.textSecondary,
                                size: 18,
                              ),
                              onPressed: () {
                                controller.clear();
                                onChanged('');
                              },
                            )
                          : null,
                    ),
                  ),
                ),
              ),
              if (trailingAction != null) ...[
                const SizedBox(width: 8),
                trailingAction!,
              ],
            ],
          ),
          if (filters != null && filters!.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: filters!.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final f = filters![i];
                  final sel = selectedFilter == f;
                  final label = filterLabelBuilder?.call(f) ?? f;
                  return FilterChip(
                    label: Text(label),
                    selected: sel,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      onFilterSelected?.call(f);
                    },
                    selectedColor: g.primary.withValues(alpha: 0.16),
                    checkmarkColor: g.primary,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      color: sel ? g.primary : g.textSecondary,
                      fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Floating Glass Pill Bottom Navigation Bar ────────────────────────────────

class FloatingGlassNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  const FloatingGlassNavBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: g.cardShadow.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                decoration: BoxDecoration(
                  color: g.glassSurface,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: g.glassBorder, width: 1.1),
                ),
                child: NavigationBar(
                  height: 66,
                  backgroundColor: Colors.transparent,
                  selectedIndex: selectedIndex,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  onDestinationSelected: (i) {
                    HapticFeedback.selectionClick();
                    onDestinationSelected(i);
                  },
                  destinations: destinations,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Reusable Status Pill & Empty State ───────────────────────────────────────

class GrihaStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final Color background;
  final IconData? icon;

  const GrihaStatusBadge({
    super.key,
    required this.label,
    required this.color,
    required this.background,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class GrihaEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const GrihaEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 60),
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: g.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              border: Border.all(color: g.surfaceBorder),
            ),
            child: Icon(icon, size: 42, color: g.primary.withValues(alpha: 0.65)),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: g.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: TextStyle(color: g.textSecondary, fontSize: 13),
          ),
        ],
        if (action != null) ...[
          const SizedBox(height: 18),
          Center(child: action!),
        ],
      ],
    );
  }
}

// ── Full Notice Detail Sheet ─────────────────────────────────────────────────

void showNoticeDetailSheet(BuildContext context, Notice notice) {
  final g = context.griha;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: g.surfaceBorder),
      ),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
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
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: g.infoBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.campaign_rounded, color: g.info, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Society Notice',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: g.info,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        notice.head,
                        style: AppTheme.display(context, size: 19),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                GrihaStatusBadge(
                  label: notice.date,
                  color: g.textSecondary,
                  background: g.background,
                  icon: Icons.calendar_today_rounded,
                ),
                GrihaStatusBadge(
                  label: 'By ${notice.issueBy}',
                  color: g.primary,
                  background: g.primary.withValues(alpha: 0.1),
                  icon: Icons.person_rounded,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Divider(color: g.divider),
            const SizedBox(height: 14),
            Text(
              notice.content,
              style: TextStyle(
                color: g.textPrimary,
                fontSize: 14.5,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ── 3D Celebration Confirmation Dialog ───────────────────────────────────────

Future<void> show3DSuccessDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
}) async {
  HapticFeedback.mediumImpact();
  final g = context.griha;
  await showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Success',
    transitionDuration: const Duration(milliseconds: 360),
    pageBuilder: (_, __, ___) => Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 280,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: g.surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: g.surfaceBorder),
            boxShadow: [
              BoxShadow(
                color: g.primary.withValues(alpha: 0.25),
                blurRadius: 30,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 650),
                curve: Curves.elasticOut,
                builder: (_, t, child) {
                  final angle = (1.0 - t) * math.pi;
                  final m = Matrix4.identity()
                    ..setEntry(3, 2, 0.001)
                    ..rotateY(angle)
                    ..scaleByDouble(t.clamp(0.4, 1.2), t.clamp(0.4, 1.2), 1.0, 1.0);
                  return Transform(
                    alignment: Alignment.center,
                    transform: m,
                    child: child,
                  );
                },
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [g.success, Color.lerp(g.success, Colors.white, 0.25)!],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: g.success.withValues(alpha: 0.35),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.verified_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTheme.display(context, size: 19),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(color: g.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    transitionBuilder: (_, anim, __, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        child: child,
      ),
    ),
  );
}

// ── Reusable Error Banner / Retry View ───────────────────────────────────────

class GrihaErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final bool showServerConfig;

  const GrihaErrorState({
    super.key,
    required this.message,
    required this.onRetry,
    this.showServerConfig = true,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 52),
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: g.dangerBg,
              shape: BoxShape.circle,
              border: Border.all(color: g.danger.withValues(alpha: 0.3)),
            ),
            child: Icon(Icons.cloud_off_rounded, size: 38, color: g.danger),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Unable to load data',
          textAlign: TextAlign.center,
          style: AppTheme.display(context, size: 18),
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: g.textSecondary, fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
            if (showServerConfig)
              OutlinedButton.icon(
                onPressed: () async {
                  final updated = await showServerUrlDialog(context);
                  if (updated == true) onRetry();
                },
                icon: const Icon(Icons.dns_rounded, size: 18),
                label: const Text('Server URL'),
              ),
          ],
        ),
      ],
    );
  }
}

// ── Server URL Config Dialog ─────────────────────────────────────────────────

Future<bool?> showServerUrlDialog(BuildContext context) async {
  final ctrl = TextEditingController(text: ApiService.baseUrl);
  String? error;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final g = ctx.griha;
        return AlertDialog(
          title: const Text('Backend Server URL'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Point Griha to your society server (e.g. http://10.0.2.2:8000 for Android emulator or your LAN IP).',
                style: TextStyle(fontSize: 12.5, color: g.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: 'Server URL',
                  hintText: 'http://localhost:8000',
                  errorText: error,
                  prefixIcon: Icon(Icons.link_rounded, color: g.primary),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await ApiService.resetServerUrl();
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Reset Default'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  await ApiService.setServerUrl(ctrl.text);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setState(() => error = ApiService.friendlyError(e));
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
  ctrl.dispose();
  return result;
}

// ── Change Password Sheet & Default-Password Banner ──────────────────────────

class MustChangePasswordBanner extends StatelessWidget {
  final VoidCallback onChangeNow;
  final VoidCallback onDismiss;

  const MustChangePasswordBanner({
    super.key,
    required this.onChangeNow,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: g.warningBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: g.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, color: g.warningFg, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You are using a default password. Update it to secure your account.',
              style: TextStyle(fontSize: 12, color: g.warningFg, height: 1.3),
            ),
          ),
          TextButton(
            onPressed: onChangeNow,
            style: TextButton.styleFrom(
              foregroundColor: g.warningFg,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Update', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, size: 16, color: g.warningFg),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

Future<bool?> showChangePasswordSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _ChangePasswordSheet(),
  );
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cur = _currentCtrl.text.trim();
    final next = _newCtrl.text.trim();
    final conf = _confirmCtrl.text.trim();

    if (cur.isEmpty || next.isEmpty) {
      setState(() => _error = 'Please fill in all password fields.');
      return;
    }
    if (next.length < 6) {
      setState(() => _error = 'New password must be at least 6 characters.');
      return;
    }
    if (next != conf) {
      setState(() => _error = 'New password and confirmation do not match.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService.changePassword(cur, next);
      if (!mounted) return;
      Navigator.pop(context, true);
      show3DSuccessDialog(
        context,
        title: 'Password Updated',
        subtitle: 'Your new password is active for future sign-ins.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = ApiService.friendlyError(e);
      });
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
            Text('Change Password', style: AppTheme.display(context, size: 19)),
            const SizedBox(height: 16),
            TextField(
              controller: _currentCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Current Password',
                prefixIcon: Icon(Icons.lock_outline_rounded, color: g.primary),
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
            const SizedBox(height: 12),
            TextField(
              controller: _newCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'New Password (min 6 chars)',
                prefixIcon: Icon(Icons.key_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Confirm New Password',
                prefixIcon: Icon(Icons.check_circle_outline_rounded, color: g.primary),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: g.danger, fontSize: 12.5)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Update Password'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
