import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'store.dart';
import 'theme.dart';

enum Haptic { none, selection, light, medium, heavy }

/// Haptics, gated by the "Haptics" switch in Settings.
abstract final class Haptics {
  static void play(Haptic kind) {
    if (!Store.instance.haptics) return;
    switch (kind) {
      case Haptic.none:
        return;
      case Haptic.selection:
        HapticFeedback.selectionClick();
      case Haptic.light:
        HapticFeedback.lightImpact();
      case Haptic.medium:
        HapticFeedback.mediumImpact();
      case Haptic.heavy:
        HapticFeedback.heavyImpact();
    }
  }
}

/// Tap target with a springy press: shrinks slightly while held and
/// gives a haptic tick on release. Respects "Reduce Motion".
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.haptic = Haptic.light,
    this.pressedScale = 0.97,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Haptic haptic;
  final double pressedScale;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final body = AnimatedScale(
      scale: _down && !reduce ? widget.pressedScale : 1,
      duration: _down ? const Duration(milliseconds: 90) : Motion.normal,
      curve: Motion.curve,
      child: widget.child,
    );
    if (!enabled) return body;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => _set(true),
        onTapUp: widget.onTap == null ? null : (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap == null
            ? null
            : () {
                Haptics.play(widget.haptic);
                widget.onTap!();
              },
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                Haptics.play(Haptic.medium);
                widget.onLongPress!();
              },
        child: body,
      ),
    );
  }
}
