import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'buttons.dart';
import 'glass.dart';
import 'theme.dart';

/// Translucent glass top bar for pushed pages: round back button on the
/// left, centered title, optional trailing action. Hairline on the bottom.
class NoirTopBar extends StatelessWidget implements PreferredSizeWidget {
  const NoirTopBar({super.key, this.title, this.trailing, this.onBack});

  final Widget? title;
  final Widget? trailing;
  final VoidCallback? onBack;

  static const double height = 52;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    final opaque = Glass.isOpaque(context);
    Widget bar = Container(
      height: height + top,
      padding: EdgeInsets.only(top: top, left: 8, right: 8),
      decoration: BoxDecoration(
        color: opaque ? N.bg : N.glass,
        border: Border(bottom: BorderSide(color: N.line, width: 0.33)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Align(
              alignment: Alignment.centerLeft,
              child: PageBackButton(onGlass: true, onPressed: onBack),
            ),
          ),
          Expanded(child: Center(child: title)),
          SizedBox(
            width: 52,
            child: Align(alignment: Alignment.centerRight, child: trailing),
          ),
        ],
      ),
    );
    if (!opaque) {
      bar = ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: bar,
        ),
      );
    }
    return bar;
  }
}
