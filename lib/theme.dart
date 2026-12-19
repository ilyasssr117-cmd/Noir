import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart'
    show CupertinoPageRoute, CupertinoThemeData;
import 'package:flutter/material.dart';

/// NOIR on iOS conventions: true black, system grays, hairline separators,
/// one signal-red tint, system type. Nothing decorative.
abstract final class N {
  static const red = Color(0xFFFF1E3C); // NOIR signal red
  static const redDark = Color(0xFFD90429); // fills that carry white text

  static bool dark = true;

  /// Feed background (Home, Search, player).
  static Color get bg => dark ? const Color(0xFF000000) : Colors.white;

  /// Grouped background (Settings, Library).
  static Color get groupBg =>
      dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
  static Color get surface =>
      dark ? const Color(0xFF17171A) : Colors.white; // grouped rows
  static Color get surface2 => dark
      ? const Color(0xFF2C2C2E)
      : const Color(0xFFE5E5EA); // image placeholders
  static Color get fill => dark
      ? const Color(0xFF1D1D1F)
      : const Color(0xFFEEEEF0); // search field, chips, segmented
  static Color get line =>
      dark ? const Color(0xFF2E2E33) : const Color(0xFFD8D8DE);
  static Color get text => dark ? Colors.white : Colors.black;
  static Color get sub =>
      dark ? const Color(0xFF98989F) : const Color(0xFF6C6C70);
  static Color get faint => const Color(0xFF8E8E93);

  /// Translucent fill of every glass surface (dock, toast).
  static Color get glass =>
      dark ? const Color(0xB30C0C0E) : const Color(0xCCF7F7F9);

  static const rCard = 14.0; // artwork corner
  static const rField = 12.0;
  static const dockBar = 58.0; // floating glass dock height

  static TextStyle get title => TextStyle(
        fontSize: 26,
        height: 1.08,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: text,
      );
  static TextStyle get head => TextStyle(
        fontSize: 19,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: text,
      );
  static TextStyle get card => TextStyle(
        fontSize: 13.5,
        height: 1.22,
        fontWeight: FontWeight.w600,
        color: text,
      );
  static TextStyle get body =>
      TextStyle(fontSize: 15, height: 1.35, color: sub);
  static TextStyle get label =>
      TextStyle(fontSize: 15, height: 1.25, color: text);
  static TextStyle get caption =>
      TextStyle(fontSize: 12, height: 1.3, color: sub);
  static TextStyle get overline => const TextStyle(
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.2,
        color: red,
      );
}

/// Corner radii, one descending scale by role.
abstract final class Radii {
  static const double pill = 999;
  static const double dock = 28; // floating bar; indicator = dock - padding
  static const double button = 16;
  static const double card = 18; // grouped lists
}

abstract final class Motion {
  static const Duration quick = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration fade = Duration(milliseconds: 260);
  static const Curve curve = Curves.easeOutCubic;
}

extension Ctx on BuildContext {
  double get margin => MediaQuery.sizeOf(this).shortestSide < 600 ? 16 : 24;
  EdgeInsets get safe => MediaQuery.viewPaddingOf(this);
  int get cols => MediaQuery.sizeOf(this).shortestSide < 600 ? 2 : 3;

  /// Gap between the floating dock and the screen's bottom edge.
  double get dockBottomGap => safe.bottom > 14 ? safe.bottom - 4 : 10.0;

  /// Bottom padding that keeps scrolling content clear of the dock.
  double get dockInset => N.dockBar + dockBottomGap + 24;
}

OverlayEntry? _toastEntry;
Timer? _toastTimer;

/// iOS-style HUD: a small blurred capsule that fades in, never covers the
/// tab bar, and disappears on its own (replaces the Material snackbar).
void toast(BuildContext context, String message, {bool aboveDock = false}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _toastTimer?.cancel();
  _toastEntry?.remove();
  final bottom = aboveDock
      ? context.dockBottomGap + N.dockBar + 14
      : context.safe.bottom + 18;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: 24,
      right: 24,
      bottom: bottom,
      child: IgnorePointer(child: Center(child: _ToastPill(message))),
    ),
  );
  _toastEntry = entry;
  overlay.insert(entry);
  _toastTimer = Timer(const Duration(milliseconds: 2200), () {
    if (identical(_toastEntry, entry)) {
      entry.remove();
      _toastEntry = null;
    }
  });
}

class _ToastPill extends StatelessWidget {
  const _ToastPill(this.message);
  final String message;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child:
            Transform.translate(offset: Offset(0, (1 - t) * 10), child: child),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color:
                  (N.dark ? const Color(0xFF26262B) : const Color(0xFFF2F2F7))
                      .withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: N.line, width: 0.33),
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: N.text,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Carries the effective brightness down the tree. Widgets that read the
/// global [N] palette depend on this, so a Dark/Light switch rebuilds them
/// with the new palette instead of leaving the previous one on screen.
class BrightnessScope extends InheritedWidget {
  const BrightnessScope({
    super.key,
    required this.brightness,
    required super.child,
  });

  final Brightness brightness;

  static Brightness of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BrightnessScope>()
          ?.brightness ??
      Theme.of(context).brightness;

  @override
  bool updateShouldNotify(BrightnessScope old) => brightness != old.brightness;
}

/// Pure: building a theme must NOT mutate [N.dark]. MaterialApp builds the
/// light and dark themes back to back, so a side effect here left the
/// global palette describing whichever theme was built last — the exact
/// Dark-selected-but-light-UI bug. [N.dark] is set once, from the
/// effective brightness, in the app builder.
ThemeData noirTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final bg = dark ? const Color(0xFF000000) : Colors.white;
  final surface = dark ? const Color(0xFF1C1C1E) : Colors.white;
  final line = dark ? const Color(0xFF38383A) : const Color(0xFFD1D1D6);
  final text = dark ? Colors.white : Colors.black;
  final base = ThemeData(
    useMaterial3: true,
    brightness: b,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    colorScheme: base.colorScheme.copyWith(primary: N.red, surface: surface),
    cupertinoOverrideTheme: CupertinoThemeData(
      brightness: b,
      primaryColor: N.red,
      scaffoldBackgroundColor: bg,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg.withValues(alpha: 0.86),
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: line, width: 0.33)),
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: text,
      ),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 0.5, space: 0.5),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: N.red),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? N.red : null,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF2C2C2E),
      contentTextStyle: const TextStyle(fontSize: 15, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

/// Always the iOS push transition: edge-swipe back works on every device.
Route<T> pageRoute<T>(BuildContext context, WidgetBuilder builder) =>
    CupertinoPageRoute<T>(builder: builder);

const scrollPhysics = BouncingScrollPhysics(
  parent: AlwaysScrollableScrollPhysics(),
);

/// Compact glass navigation bar: 28pt title, blurred translucent
/// background, hairline bottom. No huge empty large-title area.
Widget navBar(BuildContext context, String title, {bool grouped = false}) {
  // The header extent MUST include the status-bar / Dynamic Island inset:
  // a fixed 52-64pt extent with SafeArea inside left only a few points for
  // the title on notched iPhones, clipping its top (reported on device).
  final top = MediaQuery.viewPaddingOf(context).top;
  return SliverPersistentHeader(
    pinned: true,
    delegate: _NavHeader(title, grouped, top),
  );
}

class _NavHeader extends SliverPersistentHeaderDelegate {
  const _NavHeader(this.title, this.grouped, this.topInset);
  final String title;
  final bool grouped;
  final double topInset;

  @override
  double get minExtent => topInset + 50;
  @override
  double get maxExtent => topInset + 62;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final t = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final bg = grouped ? N.groupBg : N.bg;
    final opaque = MediaQuery.highContrastOf(context);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg.withValues(alpha: opaque ? 1 : 0.72 + 0.2 * t),
            border: Border(
              bottom: BorderSide(
                color: N.line.withValues(alpha: t),
                width: 0.5,
              ),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding:
                  EdgeInsets.fromLTRB(context.margin, 0, context.margin, 8),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 26 - 5 * t,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: N.text,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_NavHeader old) =>
      title != old.title || grouped != old.grouped || topInset != old.topInset;
}
