import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Liquid Glass design system.
///
/// Two layers, strictly separated:
/// - **Content layer**: layered solid surfaces ([N.bg], [N.surface],
///   [N.fill]) — readable, cheap, never blurred.
/// - **Control layer**: only floating bars, detached controls and
///   focused overlays (dock, top bars, toast, over-video buttons) use
///   glass: Gaussian blur + saturation/brightness compensation so
///   colours behind stay vivid, a translucent tint, a diagonal light
///   gradient and a 1px specular edge.
///
/// Accessibility: when the system asks for higher contrast / reduced
/// transparency (Flutter surfaces both through `highContrast`), every
/// glass surface falls back to a solid opaque fill — text never sits
/// on a busy blur. Animations honour `disableAnimations` at their
/// call sites (dock, pressables, skeleton).
abstract final class Glass {
  static bool enabled = true;

  /// True when glass must render opaque: Increase Contrast /
  /// Reduce Transparency, or glass disabled wholesale.
  static bool isOpaque(BuildContext context) =>
      !enabled || MediaQuery.highContrastOf(context);

  /// The glass backdrop filter: blur, then a saturation lift
  /// (×1.35) with a slight brightness compensation, composed so the
  /// backdrop is sampled once. Without the lift, blurred content
  /// reads grey and washed out — the classic fake-glass look.
  static ui.ImageFilter filter(double sigma, {required bool dark}) {
    const s = 1.6; // saturation
    const lumR = 0.2126, lumG = 0.7152, lumB = 0.0722;
    final lift = dark ? 6.0 : 2.0; // brightness compensation (0-255)
    final matrix = <double>[
      lumR * (1 - s) + s, lumG * (1 - s), lumB * (1 - s), 0, lift, //
      lumR * (1 - s), lumG * (1 - s) + s, lumB * (1 - s), 0, lift, //
      lumR * (1 - s), lumG * (1 - s), lumB * (1 - s) + s, 0, lift, //
      0, 0, 0, 1, 0,
    ];
    return ui.ImageFilter.compose(
      outer: ui.ColorFilter.matrix(matrix),
      inner: ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.clamp,
      ),
    );
  }
}

/// One glass surface. Never nest these (no stacked BackdropFilters in
/// one subtree): a control sitting on a glass bar renders solid.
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
                  Colors.white.withValues(alpha: dark ? 0.18 : 0.5),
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
              filter: Glass.filter(sigma, dark: dark),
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

    // The blur is the most expensive layer on screen; isolate its
    // compositing so scrolling content does not repaint it.
    return RepaintBoundary(child: clipped);
  }
}

/// Floating glass bar (dock, detached toolbars): a [GlassSurface]
/// with bar proportions. Content inside must render solid — no
/// nested blur.
class LiquidGlassBar extends StatelessWidget {
  const LiquidGlassBar({
    super.key,
    required this.child,
    this.borderRadius = Radii.dock,
    this.padding,
    this.sigma = 22,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double sigma;

  @override
  Widget build(BuildContext context) => GlassSurface(
        borderRadius: borderRadius,
        sigma: sigma,
        padding: padding,
        child: child,
      );
}

/// Dimming scrim behind text/controls over photos or video, so
/// contrast holds whatever the frame contains. Gradient form fades
/// to transparent; flat form dims evenly. Never intercepts touches.
class GlassScrim extends StatelessWidget {
  const GlassScrim.flat({super.key, this.alpha = 0.4}) : gradient = false;
  const GlassScrim.gradient({super.key, this.alpha = 0.55}) : gradient = true;

  final double alpha;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    if (!gradient) {
      return IgnorePointer(
        child: ColoredBox(color: Colors.black.withValues(alpha: alpha)),
      );
    }
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: alpha),
              Colors.transparent,
              Colors.transparent,
              Colors.black.withValues(alpha: alpha),
            ],
            stops: const [0, 0.28, 0.72, 1],
          ),
        ),
      ),
    );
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
      // 1px specular edge: brightest where light catches the
      // top-left, fading around the rim.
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
