import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import 'glass.dart';
import 'theme.dart';
import 'touch.dart';

enum NoirTab { home, search, library, settings }

const double kDockPadding = 5;
const double kDockMinimizedHeight = 48;

/// Floating glass tab bar. A glass indicator slides under the selected tab;
/// press and hold, then drag across to scrub between tabs. Shrinks to icons
/// only while a feed scrolls (iOS 26 style).
class NoirDock extends StatefulWidget {
  const NoirDock({
    super.key,
    required this.selected,
    required this.onSelect,
    this.minimized = false,
  });

  final NoirTab selected;
  final ValueChanged<NoirTab> onSelect;
  final bool minimized;

  @override
  State<NoirDock> createState() => _NoirDockState();
}

class _NoirDockState extends State<NoirDock> {
  static const _tabs = <({NoirTab tab, IconData icon, String label})>[
    (tab: NoirTab.home, icon: CupertinoIcons.house_fill, label: 'Home'),
    (tab: NoirTab.search, icon: CupertinoIcons.search, label: 'Search'),
    (
      tab: NoirTab.library,
      icon: CupertinoIcons.collections_solid,
      label: 'Library'
    ),
    (tab: NoirTab.settings, icon: CupertinoIcons.gear_solid, label: 'Settings'),
  ];

  final GlobalKey _barKey = GlobalKey();
  bool _dragging = false;
  NoirTab? _hovered;
  double? _dragLeft;

  NoirTab get _indicatorTab =>
      _dragging ? (_hovered ?? widget.selected) : widget.selected;

  double _itemWidth(RenderBox bar) => bar.size.width / _tabs.length;

  void _beginDrag(NoirTab tab) {
    final bar = _barKey.currentContext?.findRenderObject() as RenderBox?;
    if (bar == null || !bar.hasSize) return;
    final w = _itemWidth(bar);
    final i = _tabs.indexWhere((t) => t.tab == tab);
    setState(() {
      _dragging = true;
      _hovered = tab;
      _dragLeft = i * w;
    });
    Haptics.play(Haptic.medium);
  }

  void _updateDrag(Offset global) {
    final bar = _barKey.currentContext?.findRenderObject() as RenderBox?;
    if (bar == null || !bar.hasSize) return;
    final local = bar.globalToLocal(global);
    final w = _itemWidth(bar);
    final index = (local.dx / w).floor().clamp(0, _tabs.length - 1).toInt();
    final next = _tabs[index].tab;
    if (next != _hovered) Haptics.play(Haptic.selection);
    setState(() {
      _hovered = next;
      _dragLeft = (local.dx - w / 2).clamp(0.0, bar.size.width - w).toDouble();
    });
  }

  void _endDrag() {
    final target = _hovered;
    setState(() {
      _dragging = false;
      _hovered = null;
      _dragLeft = null;
    });
    if (target != null && target != widget.selected) {
      Haptics.play(Haptic.light);
      widget.onSelect(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = context.dockBottomGap;
    final width = math.min(MediaQuery.sizeOf(context).width - 40, 380.0);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final dur = reduce ? Duration.zero : Motion.normal;
    final height = widget.minimized ? kDockMinimizedHeight : N.dockBar;

    return SizedBox(
      height: height + bottom,
      width: double.infinity,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: AnimatedContainer(
            duration: dur,
            curve: Motion.curve,
            width: width,
            height: height,
            child: LiquidGlassBar(
              borderRadius: Radii.dock,
              padding: const EdgeInsets.all(kDockPadding),
              child: LayoutBuilder(
                builder: (context, c) {
                  final w = c.maxWidth / _tabs.length;
                  final selLeft = _tabs
                          .indexWhere((t) => t.tab == _indicatorTab)
                          .clamp(0, _tabs.length - 1) *
                      w;
                  final left = _dragging ? (_dragLeft ?? selLeft) : selLeft;
                  final indicator = Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: const _Indicator(),
                  );
                  return SizedBox(
                    key: _barKey,
                    height: c.maxHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (_dragging)
                          Positioned(
                            left: left,
                            top: 0,
                            bottom: 0,
                            width: w,
                            child: indicator,
                          )
                        else
                          AnimatedPositioned(
                            duration: reduce
                                ? Duration.zero
                                : const Duration(milliseconds: 230),
                            curve: Motion.curve,
                            left: left,
                            top: 0,
                            bottom: 0,
                            width: w,
                            child: indicator,
                          ),
                        Row(
                          children: [
                            for (final t in _tabs)
                              SizedBox(
                                width: w,
                                child: _Item(
                                  height: c.maxHeight,
                                  compact: widget.minimized,
                                  icon: t.icon,
                                  label: t.label,
                                  active: _indicatorTab == t.tab,
                                  onTap: () {
                                    Haptics.play(Haptic.selection);
                                    widget.onSelect(t.tab);
                                  },
                                  onLongPressStart: () => _beginDrag(t.tab),
                                  onLongPressMove: _updateDrag,
                                  onLongPressEnd: _endDrag,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The single selected-state frame: a soft red-tinted glass capsule.
class _Indicator extends StatelessWidget {
  const _Indicator();

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(Radii.dock - kDockPadding);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: N.red.withValues(alpha: N.dark ? 0.14 : 0.10),
        borderRadius: r,
        border: Border.all(
          color: N.red.withValues(alpha: N.dark ? 0.28 : 0.22),
          width: 0.5,
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.label,
    required this.active,
    required this.height,
    required this.compact,
    required this.onTap,
    required this.onLongPressStart,
    required this.onLongPressMove,
    required this.onLongPressEnd,
  });

  final IconData icon;
  final String label;
  final bool active;
  final double height;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onLongPressStart;
  final ValueChanged<Offset> onLongPressMove;
  final VoidCallback onLongPressEnd;

  @override
  Widget build(BuildContext context) {
    final color = active ? N.red : N.faint;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPressStart: (_) => onLongPressStart(),
        onLongPressMoveUpdate: (d) => onLongPressMove(d.globalPosition),
        onLongPressEnd: (_) => onLongPressEnd(),
        child: SizedBox(
          height: height,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: active ? 1.08 : 1,
                duration: Motion.quick,
                curve: Motion.curve,
                child: Icon(icon, size: 21, color: color),
              ),
              if (!compact) ...[
                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: Motion.quick,
                  curve: Motion.curve,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.1,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: 0.1,
                    color: active ? N.text : N.faint,
                  ),
                  child: Text(label, maxLines: 1, overflow: TextOverflow.clip),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
