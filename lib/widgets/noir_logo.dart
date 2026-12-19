import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../app_theme.dart';

/// NOIR identity mark, drawn in code: a broken crimson aperture ring
/// (three arcs, camera iris) around a solid play triangle, on deep
/// black-red glass. Not a letter, not an emoji — a real logo.
class NoirLogo extends StatelessWidget {
  const NoirLogo({super.key, this.size = 44, this.glow = true});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final r = size * 0.28; // concentric with iOS squircle-ish corners
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A0A10), Color(0xFF0B0507)],
        ),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.35),
                  blurRadius: size * 0.45,
                  offset: Offset(0, size * 0.12),
                ),
              ]
            : null,
      ),
      child: CustomPaint(painter: _AperturePainter()),
    );
  }
}

class _AperturePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.30;
    final rect = Rect.fromCircle(center: c, radius: radius);
    // Three aperture arcs with gaps, crimson gradient sweep.
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.085
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        colors: [Color(0xFFFF5C73), Color(0xFFFF2E4D), Color(0xFFB3122E), Color(0xFFFF5C73)],
      ).createShader(rect);
    for (var i = 0; i < 3; i++) {
      final start = -math.pi / 2 + i * (2 * math.pi / 3);
      canvas.drawArc(rect, start, 2 * math.pi / 3 - 0.55, false, arcPaint);
    }
    // Play triangle, optically centered (shifted right).
    final w = size.width * 0.20;
    final h = size.height * 0.24;
    final path = Path()
      ..moveTo(c.dx - w * 0.38, c.dy - h / 2)
      ..lineTo(c.dx - w * 0.38, c.dy + h / 2)
      ..lineTo(c.dx + w * 0.72, c.dy)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFF7A8F), Color(0xFFFF2E4D)],
        ).createShader(Rect.fromCircle(center: c, radius: w)),
    );
    // Specular dot, top-left of the ring — Liquid Glass highlight.
    canvas.drawCircle(
      Offset(c.dx - radius * 0.72, c.dy - radius * 0.72),
      size.width * 0.022,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Wordmark: logo + NOIR letterspaced, red dot.
class NoirWordmark extends StatelessWidget {
  const NoirWordmark({super.key, this.logoSize = 44});
  final double logoSize;
  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      NoirLogo(size: logoSize),
      const SizedBox(width: 12),
      Text.rich(TextSpan(children: [
        TextSpan(
          text: 'NOIR',
          style: AppText.display.copyWith(
            fontSize: logoSize * 0.62,
            letterSpacing: 5,
            fontWeight: FontWeight.w900,
          ),
        ),
        TextSpan(
          text: '.',
          style: TextStyle(
            fontSize: logoSize * 0.62,
            fontWeight: FontWeight.w900,
            color: AppColors.accent,
          ),
        ),
      ])),
    ]);
  }
}
