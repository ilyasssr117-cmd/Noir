import 'package:flutter/cupertino.dart'
    show CupertinoPageRoute, CupertinoPageTransitionsBuilder;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

/// NOIR design system — same language as the reference app (deep ink
/// surfaces, one restrained accent family, 4pt spacing, 22px cards),
/// with NOIR identity: black-red ink + crimson accent.
abstract final class OnDark {
  static const Color background = Color(0xFF0B0507);
  static const Color surface = Color(0xFF180A0E);
  static const Color surfaceHigh = Color(0xFF2A1118);
  static const Color outline = Color(0x1FFFFFFF);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFD8C4C8);
  static const Color textTertiary = Color(0xFFA68A90);
  static const Color accentSoft = Color(0xFF3D0F18);
  static const Color error = Color(0xFFFF8A80);
}

class Palette {
  const Palette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.outline,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accentSoft,
    required this.error,
  });
  final Brightness brightness;
  final Color background, surface, surfaceHigh, outline;
  final Color textPrimary, textSecondary, textTertiary, accentSoft, error;

  static const Palette dark = Palette(
    brightness: Brightness.dark,
    background: OnDark.background,
    surface: OnDark.surface,
    surfaceHigh: OnDark.surfaceHigh,
    outline: OnDark.outline,
    textPrimary: OnDark.textPrimary,
    textSecondary: OnDark.textSecondary,
    textTertiary: OnDark.textTertiary,
    accentSoft: OnDark.accentSoft,
    error: OnDark.error,
  );
  static const Palette light = Palette(
    brightness: Brightness.light,
    background: Color(0xFFF8F4F4),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFF3E7E8),
    outline: Color(0x16000000),
    textPrimary: Color(0xFF1E0A0E),
    textSecondary: Color(0xFF553A3F),
    textTertiary: Color(0xFF7E5F64),
    accentSoft: Color(0xFFF9E3E6),
    error: Color(0xFFD93025),
  );
}

abstract final class AppColors {
  static Palette palette = Palette.dark;
  static Color get background => palette.background;
  static Color get surface => palette.surface;
  static Color get surfaceHigh => palette.surfaceHigh;
  static Color get outline => palette.outline;
  static Color get textPrimary => palette.textPrimary;
  static Color get textSecondary => palette.textSecondary;
  static Color get textTertiary => palette.textTertiary;
  static Color get accentSoft => palette.accentSoft;
  static Color get error => palette.error;
  static Color get divider => palette.outline;

  /// NOIR crimson accent family.
  static const Color accent = Color(0xFFFF2E4D);
  static const Color accentRose = Color(0xFFFF5C73);
  static const Color accentPlum = Color(0xFFB3122E);
  static const Color accentMuted = Color(0xFFC47A86);
  static const Color backgroundDeep = Color(0xFF050203);
  static Color get accentStrong => palette.brightness == Brightness.light
      ? const Color(0xFFD90429)
      : const Color(0xFFFF2E4D);
  static Color get accentForeground =>
      palette.brightness == Brightness.light ? accentStrong : accentRose;
  static const Color star = Color(0xFFFFC857);
  static const Color success = Color(0xFF4CC38A);
  static const Color warning = Color(0xFFFFB224);
  static const Color focusRing = Color(0xFFF7F8FF);
}

abstract final class Gaps {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
}

abstract final class Radii {
  static const double card = 22, button = 16, field = 16, pill = 999;
  static const double small = 12, medium = 22, large = 26, hero = 28;
}

abstract final class Motion {
  static const Duration quick = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration fade = Duration(milliseconds: 320);
  static const Duration scroll = Duration(milliseconds: 260);
  static const Curve curve = Curves.easeOutCubic;
}

extension UiScale on BuildContext {
  bool get isPhone => MediaQuery.sizeOf(this).shortestSide < 600;
  double get uiScale =>
      (MediaQuery.sizeOf(this).shortestSide / 390).clamp(0.9, 1.25).toDouble();
  double s(double value) => value * uiScale;
  double get hMargin => isPhone ? 16 : 24;
  EdgeInsets get safe => MediaQuery.viewPaddingOf(this);
}

int videoGridColumns(BuildContext context) => context.isPhone ? 2 : 3;

class TextSet {
  const TextSet(this.palette);
  final Palette palette;
  TextStyle get display => TextStyle(fontSize: 28, height: 1.12, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: palette.textPrimary);
  TextStyle get headline => TextStyle(fontSize: 21, height: 1.18, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: palette.textPrimary);
  TextStyle get title => TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w600, color: palette.textPrimary);
  TextStyle get cardTitle => TextStyle(fontSize: 15, height: 1.25, fontWeight: FontWeight.w600, color: palette.textPrimary);
  TextStyle get body => TextStyle(fontSize: 14, height: 1.4, color: palette.textSecondary);
  TextStyle get label => TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w600, color: palette.textPrimary);
  TextStyle get caption => TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w500, color: palette.textTertiary);
  TextStyle get overline => TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: AppColors.accentForeground);
}

abstract final class AppText {
  static TextSet get _set => TextSet(AppColors.palette);
  static TextStyle get display => _set.display;
  static TextStyle get headline => _set.headline;
  static TextStyle get title => _set.title;
  static TextStyle get cardTitle => _set.cardTitle;
  static TextStyle get body => _set.body;
  static TextStyle get label => _set.label;
  static TextStyle get caption => _set.caption;
  static TextStyle get overline => _set.overline;
}

const TextSet darkText = TextSet(Palette.dark);

ThemeData buildAppTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
  AppColors.palette = p;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: p.background,
    colorScheme: ColorScheme.fromSeed(seedColor: AppColors.accent, brightness: brightness, surface: p.surface),
    splashFactory: NoSplash.splashFactory,
    iconTheme: IconThemeData(size: 20, opticalSize: 20, color: p.textSecondary),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: p.textPrimary, displayColor: p.textPrimary),
    appBarTheme: AppBarTheme(
      backgroundColor: p.background, foregroundColor: p.textPrimary,
      elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
      titleTextStyle: TextStyle(color: p.textPrimary, fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        iconSize: const WidgetStatePropertyAll(20),
        shape: const WidgetStatePropertyAll(CircleBorder()),
        overlayColor: WidgetStatePropertyAll(AppColors.accent.withValues(alpha: 0.10)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, isDense: true, fillColor: p.surfaceHigh,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: TextStyle(color: p.textTertiary),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.field), borderSide: BorderSide(color: p.outline)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.field), borderSide: BorderSide(color: p.outline)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.field), borderSide: const BorderSide(color: AppColors.accent, width: 1.4)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
      titleTextStyle: TextSet(p).title, contentTextStyle: TextSet(p).body,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface, surfaceTintColor: Colors.transparent,
      showDragHandle: true, dragHandleColor: p.textTertiary.withValues(alpha: 0.5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dividerTheme: DividerThemeData(color: p.outline, thickness: 1, space: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.accent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color?>((s) => s.contains(WidgetState.selected) ? AppColors.accentStrong : null),
      trackColor: WidgetStateProperty.resolveWith<Color?>((s) => s.contains(WidgetState.selected) ? AppColors.accent.withValues(alpha: 0.35) : null),
    ),
    sliderTheme: SliderThemeData(activeTrackColor: AppColors.accent, thumbColor: AppColors.accentStrong, overlayColor: AppColors.accent.withValues(alpha: 0.12)),
    pageTransitionsTheme: const PageTransitionsTheme(builders: <TargetPlatform, PageTransitionsBuilder>{
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
      TargetPlatform.fuchsia: ZoomPageTransitionsBuilder(),
    }),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.brightness == Brightness.dark ? OnDark.surfaceHigh : const Color(0xFF33131B),
      contentTextStyle: const TextStyle(fontSize: 14, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
    ),
  );
}

Route<T> adaptivePageRoute<T>(BuildContext context, {required WidgetBuilder builder, RouteSettings? settings}) {
  final platform = Theme.of(context).platform;
  if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
    return CupertinoPageRoute<T>(builder: builder, settings: settings);
  }
  return MaterialPageRoute<T>(builder: builder, settings: settings);
}

ScrollPhysics nativeScrollPhysics(BuildContext context, {bool alwaysScrollable = false}) {
  final platform = Theme.of(context).platform;
  final cupertino = platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  if (!alwaysScrollable) return cupertino ? const BouncingScrollPhysics() : const ClampingScrollPhysics();
  return cupertino
      ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
      : const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics());
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();
  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{...super.dragDevices, PointerDeviceKind.mouse};
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}
