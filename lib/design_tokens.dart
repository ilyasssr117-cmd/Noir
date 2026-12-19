import 'package:flutter/material.dart';
import 'app_theme.dart';

/// NOIR tokens — single source of truth, mirroring the reference
/// design system structure (space / radius / type / brand / motion).
abstract final class NoirSpace {
  static const double xs = Gaps.xs, sm = Gaps.sm, md = Gaps.md;
  static const double lg = Gaps.lg, xl = Gaps.xl, xxl = Gaps.xxl;
  static const double minTouchTarget = 48;
}

abstract final class NoirRadius {
  static const double card = Radii.card, button = Radii.button;
  static const double field = Radii.field, pill = Radii.pill;
  static const double small = Radii.small, medium = Radii.medium, hero = Radii.hero;
}

abstract final class NoirType {
  static const double pageTitle = 28, sectionTitle = 20, cardTitle = 15;
  static const double body = 14, bodySecondary = 13, metadata = 12, badge = 11;
}

abstract final class NoirBrand {
  static const Color accent = AppColors.accent;
  static const Color accentRose = AppColors.accentRose;
  static const Color accentPlum = AppColors.accentPlum;
  static const LinearGradient heroWash = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFF4A0714), Color(0xFF0B0507)],
  );
  static const Color focusRing = AppColors.focusRing;
  static const double focusRingWidth = 2.5;
}

abstract final class NoirMotion {
  static const Duration fast = Duration(milliseconds: 130);
  static const Duration standard = Duration(milliseconds: 250);
  static const Curve standardCurve = Curves.easeOut;
}
