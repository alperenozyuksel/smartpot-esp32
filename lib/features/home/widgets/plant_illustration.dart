import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Haworthiopsis limifolia in a terracotta smart pot, drawn in code.
///
/// A rosette of broad, triangular dark-green leaves with pale crosswise
/// ridges (the "washboard" texture). The plant sways gently; as [vitality]
/// drops the leaves fade towards olive and droop outwards. While [watering]
/// is true, drops fall onto the soil.
class PlantIllustration extends StatefulWidget {
  const PlantIllustration({
    super.key,
    this.vitality = 1,
    this.watering = false,
    this.ledColor,
    this.animate = true,
  });

  /// 0.35 (thirsty) … 1 (healthy).
  final double vitality;
  final bool watering;

  /// Colour of the status LED on the pot. Null hides the LED.
  final Color? ledColor;
  final bool animate;

  @override
  State<PlantIllustration> createState() => _PlantIllustrationState();
}

class _PlantIllustrationState extends State<PlantIllustration>
    with TickerProviderStateMixin {
  late final AnimationController _sway = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3800),
  );
  late final AnimationController _drops = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _sway.repeat(reverse: true);
    if (widget.watering) _drops.repeat();
  }

  @override
  void didUpdateWidget(PlantIllustration old) {
    super.didUpdateWidget(old);
    if (widget.watering && !_drops.isAnimating) {
      _drops.repeat();
    } else if (!widget.watering && _drops.isAnimating) {
      _drops
        ..stop()
        ..reset();
    }
    if (widget.animate && !_sway.isAnimating) {
      _sway.repeat(reverse: true);
    } else if (!widget.animate && _sway.isAnimating) {
      _sway.stop();
    }
  }

  @override
  void dispose() {
    _sway.dispose();
    _drops.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: widget.vitality),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, vitality, _) => AnimatedBuilder(
        animation: Listenable.merge([_sway, _drops]),
        builder: (context, _) => CustomPaint(
          painter: _PlantPainter(
            sway: Curves.easeInOut.transform(_sway.value) * 2 - 1,
            vitality: vitality,
            dropsT: _drops.value,
            watering: widget.watering,
            ledColor: widget.ledColor,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _Leaf {
  const _Leaf(this.angle, this.length, this.width, this.layer);

  /// Degrees from vertical; negative leans left.
  final double angle;

  /// Fractions of the drawing's side length.
  final double length;
  final double width;

  /// 0 back … 3 centre.
  final int layer;
}

class _PlantPainter extends CustomPainter {
  _PlantPainter({
    required this.sway,
    required this.vitality,
    required this.dropsT,
    required this.watering,
    required this.ledColor,
  });

  final double sway;
  final double vitality;
  final double dropsT;
  final bool watering;
  final Color? ledColor;

  // Haworthiopsis limifolia: broad, triangular leaves in a flat, open rosette.
  static const _leaves = [
    // back ring: long and spreading
    _Leaf(-82, .37, .18, 0), _Leaf(-56, .40, .19, 0), _Leaf(-29, .42, .19, 0),
    _Leaf(0, .43, .19, 0), _Leaf(28, .42, .19, 0), _Leaf(55, .39, .19, 0),
    _Leaf(81, .36, .18, 0),
    // middle ring
    _Leaf(-68, .31, .17, 1), _Leaf(-42, .33, .175, 1), _Leaf(-14, .34, .175, 1),
    _Leaf(15, .34, .175, 1), _Leaf(43, .32, .175, 1), _Leaf(69, .30, .17, 1),
    // front ring: shorter and more upright
    _Leaf(-46, .24, .16, 2), _Leaf(-17, .25, .155, 2), _Leaf(13, .25, .155, 2),
    _Leaf(41, .23, .155, 2),
    // centre
    _Leaf(-6, .15, .11, 3), _Leaf(15, .13, .10, 3),
  ];

  static const _healthy = [
    Color(0xFF29523A),
    Color(0xFF2F6141),
    Color(0xFF3A714A),
    Color(0xFF4B8655),
  ];
  static const _thirsty = Color(0xFF8A8445);

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width, size.height);
    final cx = size.width / 2;
    final bottom = size.height / 2 + s / 2;

    final potBottom = bottom - s * 0.04;
    final potTop = bottom - s * 0.36;
    final soil = Offset(cx, potTop + s * 0.005);

    _paintShadow(canvas, cx, bottom, s);
    _paintPot(canvas, cx, potTop, potBottom, s);
    _paintSoil(canvas, soil, s);
    _paintRosette(canvas, soil, s);
    if (watering) _paintDrops(canvas, cx, size.height / 2 - s / 2, soil.dy, s);
  }

  // ---------------------------------------------------------------------------

  void _paintShadow(Canvas canvas, double cx, double bottom, double s) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, bottom - s * 0.035),
        width: s * 0.48,
        height: s * 0.06,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  void _paintPot(
    Canvas canvas,
    double cx,
    double top,
    double bottom,
    double s,
  ) {
    final rimH = s * 0.075;
    final topW = s * 0.44;
    final botW = s * 0.32;
    final bodyTop = top + rimH * 0.7;
    final r = s * 0.03;

    final body = Path()
      ..moveTo(cx - topW / 2, bodyTop)
      ..lineTo(cx + topW / 2, bodyTop)
      ..lineTo(cx + botW / 2 + r * 0.2, bottom - r)
      ..quadraticBezierTo(cx + botW / 2, bottom, cx + botW / 2 - r, bottom)
      ..lineTo(cx - botW / 2 + r, bottom)
      ..quadraticBezierTo(
        cx - botW / 2,
        bottom,
        cx - botW / 2 - r * 0.2,
        bottom - r,
      )
      ..close();

    final bodyRect = Rect.fromLTRB(
      cx - topW / 2,
      bodyTop,
      cx + topW / 2,
      bottom,
    );
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFDD8A62), AppTheme.terracotta, Color(0xFFA24F2D)],
          stops: [0, 0.45, 1],
        ).createShader(bodyRect),
    );

    // Subtle shading under the rim.
    canvas.drawRect(
      Rect.fromLTRB(cx - topW / 2, bodyTop, cx + topW / 2, bodyTop + s * 0.025),
      Paint()..color = Colors.black.withValues(alpha: 0.10),
    );

    // Rim.
    final rim = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, top + rimH / 2),
        width: s * 0.49,
        height: rimH,
      ),
      Radius.circular(s * 0.02),
    );
    canvas.drawRRect(
      rim,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFE39570), Color(0xFFC96A40), Color(0xFF9E4B2A)],
          stops: [0, 0.5, 1],
        ).createShader(rim.outerRect),
    );
    canvas.drawLine(
      Offset(rim.left + s * 0.02, rim.top + 1.5),
      Offset(rim.right - s * 0.02, rim.top + 1.5),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.25)
        ..strokeWidth = 1.5,
    );

    // Smart sensor badge with status LED.
    if (ledColor != null) {
      final badge = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, (bodyTop + bottom) / 2 + s * 0.02),
          width: s * 0.13,
          height: s * 0.05,
        ),
        Radius.circular(s * 0.025),
      );
      canvas.drawRRect(
        badge,
        Paint()..color = Colors.black.withValues(alpha: 0.22),
      );
      final led = Offset(badge.left + badge.height / 2, badge.center.dy);
      canvas.drawCircle(
        led,
        s * 0.018,
        Paint()
          ..color = ledColor!.withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(led, s * 0.009, Paint()..color = ledColor!);
      final bar = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = s * 0.008
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(led.dx + s * 0.025, led.dy),
        Offset(badge.right - s * 0.018, led.dy),
        bar,
      );
    }
  }

  void _paintSoil(Canvas canvas, Offset soil, double s) {
    final rect = Rect.fromCenter(
      center: soil,
      width: s * 0.43,
      height: s * 0.06,
    );
    canvas.drawOval(rect, Paint()..color = const Color(0xFF4A2F22));
    // A few pebbles of top dressing.
    final pebble = Paint()..color = const Color(0xFFB9A58E);
    const spots = [
      (-0.17, 0.004),
      (-0.11, -0.012),
      (0.13, -0.008),
      (0.17, 0.006),
    ];
    for (final (dx, dy) in spots) {
      canvas.drawOval(
        Rect.fromCenter(
          center: soil.translate(dx * s, dy * s),
          width: s * 0.022,
          height: s * 0.014,
        ),
        pebble,
      );
    }
  }

  void _paintRosette(Canvas canvas, Offset base, double s) {
    final thirst = ((1 - vitality) / 0.65).clamp(0.0, 1.0);
    final droop = 1 + (1 - vitality) * 0.35;
    final shrink = 0.88 + 0.12 * vitality;

    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(sway * 0.02);

    for (var i = 0; i < _leaves.length; i++) {
      final leaf = _leaves[i];
      final phase = sin(i * 1.7) * 0.6 + 1;
      final angle = (leaf.angle * droop + sway * 1.6 * phase) * pi / 180;
      final color = Color.lerp(_healthy[leaf.layer], _thirsty, thirst)!;
      canvas.save();
      canvas.rotate(angle);
      _paintLeaf(
        canvas,
        length: leaf.length * s * shrink,
        width: leaf.width * s,
        color: color,
        ridges: const [6, 5, 4, 2][leaf.layer],
        ridgeAlpha: 0.62 - thirst * 0.25,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  /// Leaf pointing up (negative y) from the origin.
  void _paintLeaf(
    Canvas canvas, {
    required double length,
    required double width,
    required Color color,
    required int ridges,
    required double ridgeAlpha,
  }) {
    final l = length;
    final w = width;
    final path = Path()
      ..moveTo(-w / 2, 0)
      ..cubicTo(-w * 0.56, -l * 0.35, -w * 0.2, -l * 0.8, 0, -l)
      ..cubicTo(w * 0.2, -l * 0.8, w * 0.56, -l * 0.35, w / 2, 0)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Color.lerp(color, const Color(0xFF9DBB7A), 0.35)!,
            color,
            Color.lerp(color, Colors.black, 0.12)!,
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromLTRB(-w / 2, -l, w / 2, 0)),
    );

    // Light sheen down one side for volume.
    final sheen = Path()
      ..moveTo(-w * 0.32, -l * 0.05)
      ..cubicTo(-w * 0.36, -l * 0.35, -w * 0.12, -l * 0.75, 0, -l * 0.95)
      ..cubicTo(-w * 0.06, -l * 0.7, -w * 0.18, -l * 0.35, -w * 0.12, -l * 0.05)
      ..close();
    canvas.drawPath(
      sheen,
      Paint()..color = Colors.white.withValues(alpha: 0.07),
    );

    // Washboard ridges: raised, pale crosswise bands.
    final ridgePaint = Paint()
      ..color = const Color(0xFFF2F5E8).withValues(alpha: ridgeAlpha)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.16)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (var k = 1; k <= ridges; k++) {
      final t = k / (ridges + 1.2);
      final y = -l * t;
      final half = w / 2 * pow(1 - t, 0.85) * 0.78;
      if (half < 1.5) continue;
      final stroke = max(1.1, w * 0.075 * (1 - t * 0.45));
      final ridge = Path()
        ..moveTo(-half, y + l * 0.012)
        ..quadraticBezierTo(0, y - l * 0.028, half, y + l * 0.012);
      canvas.drawPath(
        ridge.shift(Offset(0, stroke * 0.6)),
        shadowPaint..strokeWidth = stroke,
      );
      canvas.drawPath(ridge, ridgePaint..strokeWidth = stroke);
    }

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Color.lerp(color, Colors.black, 0.35)!.withValues(alpha: 0.5),
    );
  }

  void _paintDrops(
    Canvas canvas,
    double cx,
    double top,
    double soilY,
    double s,
  ) {
    const xs = [-0.13, -0.05, 0.03, 0.1, 0.16];
    for (var i = 0; i < xs.length; i++) {
      final p = (dropsT + i * 0.21) % 1.0;
      final y =
          top +
          s * 0.02 +
          (soilY - s * 0.06 - top) * Curves.easeIn.transform(p);
      final alpha = p < 0.8 ? 0.9 : 0.9 * (1 - p) / 0.2;
      final c = Offset(cx + xs[i] * s, y);
      final r = s * 0.016;
      final drop = Path()
        ..moveTo(c.dx, c.dy - r * 2.4)
        ..quadraticBezierTo(c.dx + r * 1.1, c.dy - r * 0.6, c.dx + r, c.dy)
        ..arcToPoint(Offset(c.dx - r, c.dy), radius: Radius.circular(r))
        ..quadraticBezierTo(
          c.dx - r * 1.1,
          c.dy - r * 0.6,
          c.dx,
          c.dy - r * 2.4,
        )
        ..close();
      canvas.drawPath(
        drop,
        Paint()..color = AppTheme.waterBlue.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_PlantPainter old) =>
      old.sway != sway ||
      old.vitality != vitality ||
      old.dropsT != dropsT ||
      old.watering != watering ||
      old.ledColor != ledColor;
}
