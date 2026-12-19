import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_theme.dart';
import '../services/storage_service.dart';

enum AppTab { home, search, reels, library, settings }

double appDockHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  final labelHeight = 12 * scale * 1.1;
  return math.max(66, 42 + labelHeight).toDouble();
}

/// Floating glass dock, same as reference: radius 27, blur, animated
/// glass indicator sliding under the selected tab.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({super.key, required this.tab, required this.onChanged});
  final AppTab tab;
  final ValueChanged<AppTab> onChanged;

  static const _tabs = <({AppTab tab, IconData icon, String label})>[
    (tab: AppTab.home, icon: CupertinoIcons.house_fill, label: 'Home'),
    (tab: AppTab.search, icon: CupertinoIcons.search, label: 'Search'),
    (tab: AppTab.reels, icon: CupertinoIcons.play_rectangle_fill, label: 'Reels'),
    (tab: AppTab.library, icon: CupertinoIcons.collections_solid, label: 'Library'),
    (tab: AppTab.settings, icon: CupertinoIcons.slider_horizontal_3, label: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.palette.brightness == Brightness.dark;
    final dockHeight = appDockHeight(context);
    final index = _tabs.indexWhere((t) => t.tab == tab);
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, context.safe.bottom + 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(27),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            height: dockHeight,
            decoration: BoxDecoration(
              color: dark ? const Color(0xCC1E070C) : const Color(0xE8F8F4F4),
              borderRadius: BorderRadius.circular(27),
              border: Border.all(color: AppColors.outline),
            ),
            child: LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth / _tabs.length;
              return Stack(children: [
                AnimatedPositioned(
                  duration: Motion.normal, curve: Motion.curve,
                  left: index * w + 5, top: 5, width: w - 10, height: dockHeight - 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: dark ? 0.22 : 0.16),
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
                    ),
                  ),
                ),
                Row(children: [
                  for (final t in _tabs)
                    Expanded(child: _TabItem(
                      icon: t.icon, label: t.label, selected: t.tab == tab,
                      onTap: () {
                        if (StorageService.instance.haptics) HapticFeedback.selectionClick();
                        onChanged(t.tab);
                      },
                    )),
                ]),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.accentForeground : AppColors.textTertiary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque, onTap: onTap,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        SizedBox(height: 30, child: Center(child: Icon(icon, size: 21, color: color))),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 11, height: 1.1, color: color,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
      ]),
    );
  }
}
