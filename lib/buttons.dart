import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoActivityIndicator;
import 'package:material_ui/material_ui.dart';

import 'glass.dart';
import 'theme.dart';
import 'touch.dart';

enum NoirButtonStyle { primary, secondary, tertiary }

/// NOIR button. primary = signal-red fill, secondary = glass-gray fill with
/// a hairline, tertiary = text only in red.
class NoirButton extends StatelessWidget {
  const NoirButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.style = NoirButtonStyle.primary,
    this.loading = false,
    this.expand = false,
    this.iconColor,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? iconColor;
  final bool compact;
  final NoirButtonStyle style;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final primary = style == NoirButtonStyle.primary;
    final tertiary = style == NoirButtonStyle.tertiary;
    final fg = primary ? Colors.white : (tertiary ? N.red : N.text);
    final bg = primary ? N.redDark : (tertiary ? Colors.transparent : N.fill);
    final border = primary || tertiary ? Colors.transparent : N.line;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Pressable(
      semanticLabel: label,
      onTap: loading ? null : onPressed,
      child: AnimatedContainer(
        duration: Motion.quick,
        constraints: BoxConstraints(
            minHeight: (compact ? 40 : 48) * scale.clamp(1.0, 1.3)),
        padding: EdgeInsets.symmetric(
            horizontal: tertiary ? 12 : (compact ? 14 : 20)),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(Radii.button),
          border: Border.all(color: border, width: 0.5),
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              CupertinoActivityIndicator(radius: 8, color: fg)
            else if (icon != null)
              Icon(icon, size: compact ? 18 : 20, color: iconColor ?? fg),
            if ((loading || icon != null) && label.isNotEmpty)
              const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: compact ? 14.5 : 16,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill chip for category rows and filters.
class NoirChip extends StatelessWidget {
  const NoirChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      semanticLabel: selected ? '$label, selected' : label,
      haptic: Haptic.selection,
      pressedScale: 0.93,
      onTap: onPressed,
      child: AnimatedContainer(
        duration: Motion.normal,
        curve: Motion.curve,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? N.redDark : N.fill,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(
            color: selected ? Colors.transparent : N.line,
            width: 0.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? Colors.white : N.text,
          ),
        ),
      ),
    );
  }
}

/// Round translucent icon button for over-video / over-artwork controls.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.label,
    this.size = 38,
    this.iconSize = 20,
    this.color = Colors.white,
    this.background = const Color(0x8C000000),
    this.border = const Color(0x26FFFFFF),
    this.blur = true,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String label;
  final double size;
  final double iconSize;
  final Color color;
  final Color background;
  final Color border;

  /// Backdrop blur. Must be false when the button sits ON a glass
  /// bar — nested BackdropFilters stack saveLayers and jank.
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final box = size < 44 ? 44.0 : size;
    return Pressable(
      semanticLabel: label,
      onTap: onTap,
      pressedScale: 0.88,
      child: SizedBox(
        width: box,
        height: box,
        child: Center(
          // Liquid glass over video: blur + saturation lift + tint
          // + hairline rim. Opaque fallback on Increase Contrast /
          // Reduce Transparency; solid when [blur] is false.
          child: ClipOval(
            child: _maybeBlur(
              context,
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (!blur || Glass.isOpaque(context))
                      ? background.withValues(alpha: 1)
                      : background,
                  border: Border.all(color: border, width: 0.5),
                ),
                child: Icon(icon, size: iconSize, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension on RoundIconButton {
  Widget _maybeBlur(BuildContext context, Widget child) {
    if (!blur || Glass.isOpaque(context)) return child;
    return BackdropFilter(
      filter: Glass.filter(14, dark: true),
      child: child,
    );
  }
}

/// Back button. Over video/artwork it is a dark circle; on a glass bar
/// ([onGlass]) it takes the theme's fill so it reads in light and dark.
class PageBackButton extends StatelessWidget {
  const PageBackButton({super.key, this.onPressed, this.onGlass = false});
  final VoidCallback? onPressed;
  final bool onGlass;

  @override
  Widget build(BuildContext context) => RoundIconButton(
        icon: Icons.arrow_back_ios_new_rounded,
        iconSize: 17,
        label: 'Back',
        color: onGlass ? N.text : Colors.white,
        background: onGlass ? N.fill : const Color(0x8C000000),
        border: onGlass ? N.line : const Color(0x26FFFFFF),
        // On a glass bar the bar already blurs; a second blur here
        // would nest BackdropFilters.
        blur: !onGlass,
        onTap: onPressed ?? () => Navigator.of(context).maybePop(),
      );
}

/// Segmented control: neutral thumb (white in light, system gray in dark),
/// selected label in full contrast. Same on every screen.
class NoirSegmented<T extends Object> extends StatelessWidget {
  const NoirSegmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final index = options.indexWhere((o) => o.$1 == value).clamp(0, options.length - 1);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: N.fill,
        borderRadius: BorderRadius.circular(11),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth / options.length;
          return SizedBox(
            height: 32,
            child: Stack(
              children: [
                // One sliding thumb, no separators between segments.
                AnimatedPositioned(
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  left: index * w,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: N.dark ? const Color(0xFF636366) : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (v, label) in options)
                      SizedBox(
                        width: w,
                        child: Pressable(
                          semanticLabel: label,
                          onTap: () {
                            if (v == value) return;
                            Haptics.play(Haptic.selection);
                            onChanged(v);
                          },
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: reduce
                                  ? Duration.zero
                                  : const Duration(milliseconds: 200),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: v == value
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: v == value ? N.text : N.sub,
                              ),
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
