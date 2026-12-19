import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'buttons.dart';
import 'cache.dart';
import 'search.dart';
import 'store.dart';
import 'theme.dart';
import 'touch.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  static const _green = Color(0xFF30D158);
  static const _blue = Color(0xFF0A84FF);
  static const _orange = Color(0xFFFF9F0A);
  static const _gray = Color(0xFF8E8E93);

  Future<void> _confirm(
    BuildContext context,
    String title,
    VoidCallback onYes,
  ) async {
    final yes = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (c) => CupertinoActionSheet(
        title: Text(title),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Clear'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (yes == true) onYes();
  }

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final m = context.margin;
    return ListenableBuilder(
      listenable: store,
      builder: (_, __) => ColoredBox(
        color: N.groupBg,
        child: CustomScrollView(
          physics: scrollPhysics,
          slivers: [
            navBar('Settings', grouped: true),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(m, 8, m, context.dockInset),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _Group('Appearance', [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: NoirSegmented<String>(
                        value: store.themeMode,
                        options: const [
                          ('system', 'System'),
                          ('dark', 'Dark'),
                          ('light', 'Light'),
                        ],
                        onChanged: store.setThemeMode,
                      ),
                    ),
                  ]),
                  _Group('Playback', [
                    _Row(
                      icon: CupertinoIcons.play_fill,
                      tint: _green,
                      title: 'Autoplay',
                      subtitle: 'Start playing when a video opens',
                      onTap: () => store.setAutoplay(!store.autoplay),
                      trailing: CupertinoSwitch(
                        value: store.autoplay,
                        onChanged: (v) {
                          Haptics.play(Haptic.selection);
                          store.setAutoplay(v);
                        },
                      ),
                    ),
                    _Row(
                      icon: CupertinoIcons.forward_end_fill,
                      tint: _green,
                      title: 'Autoplay Next',
                      subtitle: 'Continue with the next video',
                      onTap: () => store.setAutoplayNext(!store.autoplayNext),
                      trailing: CupertinoSwitch(
                        value: store.autoplayNext,
                        onChanged: (v) {
                          Haptics.play(Haptic.selection);
                          store.setAutoplayNext(v);
                        },
                      ),
                    ),
                    _Row(
                      icon: CupertinoIcons.slider_horizontal_3,
                      tint: _blue,
                      title: 'Quality',
                      value: _cap(store.quality),
                      cycles: true,
                      onTap: () {
                        const order = ['auto', 'high', 'low'];
                        store.setQuality(
                          order[(order.indexOf(store.quality) + 1) % 3],
                        );
                      },
                    ),
                    _Row(
                      icon: CupertinoIcons.speedometer,
                      tint: _orange,
                      title: 'Speed',
                      value: '${store.speed}x',
                      cycles: true,
                      onTap: () {
                        const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
                        final i = speeds.indexWhere((s) => s == store.speed);
                        store.setSpeed(speeds[(i + 1) % speeds.length]);
                      },
                    ),
                    _Row(
                      icon: CupertinoIcons.waveform,
                      tint: N.red,
                      title: 'Haptics',
                      subtitle: 'Vibrate on taps and long-press',
                      onTap: () => store.setHaptics(!store.haptics),
                      trailing: CupertinoSwitch(
                        value: store.haptics,
                        onChanged: (v) {
                          store.setHaptics(v);
                          if (v) Haptics.play(Haptic.medium);
                        },
                      ),
                    ),
                  ]),
                  _Group('Storage', [
                    _Row(
                      icon: CupertinoIcons.trash,
                      tint: _gray,
                      title: 'Clear Cache',
                      onTap: () async {
                        PaintingBinding.instance.imageCache.clear();
                        PaintingBinding.instance.imageCache.clearLiveImages();
                        await Search.instance.clearCache();
                        try {
                          await NoirImageCache.instance.emptyCache();
                        } catch (_) {}
                        if (context.mounted) {
                          toast(context, 'Cache cleared', aboveDock: true);
                        }
                      },
                    ),
                    _Row(
                      icon: CupertinoIcons.search,
                      tint: _gray,
                      title: 'Clear Search History',
                      value: '${store.searches.length}',
                      onTap: () => _confirm(
                        context,
                        'Clear search history?',
                        store.clearSearches,
                      ),
                    ),
                    _Row(
                      icon: CupertinoIcons.clock,
                      tint: N.red,
                      title: 'Clear Watch History',
                      value: '${store.history.length}',
                      onTap: () => _confirm(
                        context,
                        'Clear watch history?',
                        store.clearHistory,
                      ),
                    ),
                    _Row(
                      icon: CupertinoIcons.heart,
                      tint: N.red,
                      title: 'Clear Favorites',
                      value: '${store.favorites.length}',
                      onTap: () => _confirm(
                        context,
                        'Clear favorites?',
                        store.clearFavorites,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  const Center(child: Wordmark(mark: 28)),
                  const SizedBox(height: 8),
                  Center(child: Text('Version 1.0.0', style: N.caption)),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded card of rows with hairline dividers inset past the icon tile.
class _Group extends StatelessWidget {
  const _Group(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
            Divider(height: 0.5, thickness: 0.5, indent: 58, color: N.line));
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 7),
            child: Text(
              title.toUpperCase(),
              style: N.caption.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: N.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: N.line, width: 0.5),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.card),
              child: Column(children: rows),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tinted glyph tile, title (+ subtitle), value, accessory.
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.tint,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.cycles = false,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool cycles;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      semanticLabel: title,
      pressedScale: 1,
      haptic: Haptic.selection,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: tint),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: N.label.copyWith(fontSize: 16)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: N.caption),
                  ],
                ],
              ),
            ),
            if (value != null) ...[
              Text(value!, style: TextStyle(fontSize: 16, color: N.sub)),
              const SizedBox(width: 6),
            ],
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Icon(
                cycles
                    ? CupertinoIcons.chevron_up_chevron_down
                    : CupertinoIcons.chevron_right,
                size: 14,
                color: N.faint,
              ),
          ],
        ),
      ),
    );
  }
}
