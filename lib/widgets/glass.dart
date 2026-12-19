import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_theme.dart';

/// Liquid Glass (iOS 26) approximation, VXTUBE structure + NOIR red:
/// backdrop blur + saturation, translucent tint, specular top edge,
/// gradient rim light, inner glow, depth shadow, press spring.
abstract final class Glass {
  static bool enabled = true;
  static bool isOpaque(BuildContext context) =>
      !enabled || MediaQuery.highContrastOf(context);
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.sigma = 22,
    this.padding,
    this.tint,
    this.shadow = true,
    this.blur = true,
    this.redGlow = false,
  });
  final Widget child;
  final double borderRadius, sigma;
  final EdgeInsetsGeometry? padding;
  final Color? tint;
  final bool shadow, blur, redGlow;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.palette.brightness == Brightness.dark;
    final opaque = Glass.isOpaque(context);
    final radius = BorderRadius.circular(borderRadius);
    final fill = opaque
        ? (dark ? AppColors.surfaceHigh : AppColors.surface)
        : (tint ??
            (dark
                ? const Color(0x33FFFFFF)
                : const Color(0xC7FFFFFF)));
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
                  Colors.white.withValues(alpha: dark ? 0.16 : 0.50),
                  AppColors.accent.withValues(alpha: dark ? 0.05 : 0.03),
                  Colors.white.withValues(alpha: 0),
                ],
                stops: const [0.0, 0.45, 0.85],
              ),
      ),
      child: CustomPaint(
        foregroundPainter: _RimPainter(
          radius: borderRadius,
          dark: dark,
          opaque: opaque,
          outline: AppColors.outline,
        ),
        child:
            padding == null ? child : Padding(padding: padding!, child: child),
      ),
    );
    Widget clipped = ClipRRect(
      borderRadius: radius,
      child: (blur && !opaque)
          ? BackdropFilter(
              filter: ui.ImageFilter.compose(
                outer: ui.ImageFilter.blur(
                    sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
                inner: const ui.ColorFilter.matrix(<double>[
                  1.25, -0.10, -0.05, 0, 0, //
                  -0.05, 1.15, -0.05, 0, 0,
                  -0.05, -0.10, 1.20, 0, 0,
                  0, 0, 0, 1, 0,
                ]),
              ),
              child: content,
            )
          : content,
    );
    if (shadow && !opaque) {
      clipped = DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.38 : 0.16),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
          if (redGlow)
            BoxShadow(
              color: AppColors.accent.withValues(alpha: 0.28),
              blurRadius: 30,
              offset: const Offset(0, 6),
            ),
        ]),
        child: clipped,
      );
    }
    return RepaintBoundary(child: clipped);
  }
}

/// Specular rim: bright top-left, fading sides, faint bottom bounce —
/// the Liquid Glass edge highlight, with a whisper of crimson.
class _RimPainter extends CustomPainter {
  const _RimPainter({
    required this.radius,
    required this.dark,
    required this.opaque,
    required this.outline,
  });
  final double radius;
  final bool dark, opaque;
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
          Colors.white.withValues(alpha: dark ? 0.65 : 0.95),
          AppColors.accent.withValues(alpha: dark ? 0.18 : 0.10),
          Colors.white.withValues(alpha: dark ? 0.08 : 0.30),
          Colors.white.withValues(alpha: dark ? 0.32 : 0.70),
        ],
        stops: const [0.0, 0.35, 0.65, 1.0],
      ).createShader(rect);
    }
    canvas.drawRRect(rrect, paint);
    if (!opaque) {
      // Top specular line.
      final top = RRect.fromRectAndRadius(
        Rect.fromLTWH(1, 0.5, size.width - 2, radius),
        Radius.circular(radius),
      );
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
      canvas.drawRRect(
        top,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: dark ? 0.35 : 0.7),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RimPainter old) =>
      radius != old.radius ||
      dark != old.dark ||
      opaque != old.opaque ||
      outline != old.outline;
}

/// Pressable glass: spring scale-down + haptic, iOS feel.
class GlassPress extends StatefulWidget {
  const GlassPress({super.key, required this.child, this.onTap, this.haptic = true});
  final Widget child;
  final VoidCallback? onTap;
  final bool haptic;
  @override
  State<GlassPress> createState() => _GlassPressState();
}

class _GlassPressState extends State<GlassPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.965)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 35),
    TweenSequenceItem(
        tween: Tween(begin: 0.965, end: 1.0)
            .chain(CurveTween(curve: Curves.elasticOut)),
        weight: 65),
  ]).animate(_c);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        if (!reduceMotion) _c.forward(from: 0);
      },
      onTap: () {
        if (widget.haptic) HapticFeedback.selectionClick();
        widget.onTap?.call();
      },
      child: reduceMotion
          ? widget.child
          : ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}
