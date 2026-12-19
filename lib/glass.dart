import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Liquid-glass surface: blurred backdrop, soft tint, a diagonal light
/// gradient and a thin gradient rim. Falls back to a flat opaque fill when
/// "Increase Contrast" is on, so text never sits on a busy blur.
abstract final class Glass {
  static bool enabled = true;

  static bool isOpaque(BuildContext context) =>
      !enabled || MediaQuery.highContrastOf(context);
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = Radii.dock,
    this.sigma = 22,
    this.padding,
    this.tint,
    this.shadow = true,
    this.blur = true,
  });

  final Widget child;
  final double borderRadius;
  final double sigma;
  final EdgeInsetsGeometry? padding;
  final Color? tint;
  final bool shadow;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final dark = N.dark;
    final opaque = Glass.isOpaque(context);
    final radius = BorderRadius.circular(borderRadius);

    final Color fill = opaque ? N.surface : (tint ?? N.glass);

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        gradient: opaque
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: dark ? 0.12 : 0.45),
                  Colors.white.withValues(alpha: 0.0),
                ],
                stops: const [0.0, 0.7],
              ),
      ),
      child: CustomPaint(
        foregroundPainter: _RimPainter(
          radius: borderRadius,
          dark: dark,
          opaque: opaque,
          outline: N.line,
        ),
        child:
            padding == null ? child : Padding(padding: padding!, child: child),
      ),
    );

    Widget clipped = ClipRRect(
      borderRadius: radius,
      child: (blur && !opaque)
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: sigma,
                sigmaY: sigma,
                tileMode: TileMode.clamp,
              ),
              child: content,
            )
          : content,
    );

    if (shadow && !opaque) {
      clipped = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.45 : 0.14),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: clipped,
      );
    }

    return RepaintBoundary(child: clipped);
  }
}

class _RimPainter extends CustomPainter {
  const _RimPainter({
    required this.radius,
    required this.dark,
    required this.opaque,
    required this.outline,
  });

  final double radius;
  final bool dark;
  final bool opaque;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular((radius - 0.5).clamp(0.0, double.infinity).toDouble()),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (opaque) {
      paint.color = outline;
    } else {
      paint.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: dark ? 0.45 : 0.95),
          Colors.white.withValues(alpha: dark ? 0.05 : 0.25),
          Colors.white.withValues(alpha: dark ? 0.22 : 0.70),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);
    }
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _RimPainter old) =>
      radius != old.radius ||
      dark != old.dark ||
      opaque != old.opaque ||
      outline != old.outline;
}
