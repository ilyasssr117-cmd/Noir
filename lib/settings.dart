import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'cache.dart';
import 'search.dart';
import 'store.dart';
import 'theme.dart';
import 'touch.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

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
                    _Row(
                      icon: CupertinoIcons.circle_lefthalf_fill,
                      title: 'Appearance',
                      value: _cap(store.themeMode),
                      onTap: () async {
                        final v = await showPicker<String>(
                          context,
                          title: 'Appearance',
                          selected: store.themeMode,
                          options: const [
                            ('system', 'System'),
                            ('dark', 'Dark'),
                            ('light', 'Light'),
                          ],
                        );
                        if (v != null) store.setThemeMode(v);
                      },
                    ),
                  ]),
                  _Group('Playback', [
                    _Row(
                      icon: CupertinoIcons.play_fill,
                      title: 'Autoplay',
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
                      title: 'Autoplay Next',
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
                      title: 'Quality',
                      value: _cap(store.quality),
                      onTap: () async {
                        final v = await showPicker<String>(
                          context,
                          title: 'Quality',
                          selected: store.quality,
                          options: const [
                            ('auto', 'Auto'),
                            ('high', 'High'),
                            ('low', 'Low'),
                          ],
                        );
                        if (v != null) store.setQuality(v);
                      },
                    ),
                    _Row(
                      icon: CupertinoIcons.speedometer,
                      title: 'Speed',
                      value: '${store.speed}x',
                      onTap: () async {
                        final v = await showPicker<double>(
                          context,
                          title: 'Speed',
                          selected: store.speed,
                          options: const [
                            (0.5, '0.5x'),
                            (0.75, '0.75x'),
                            (1.0, '1x'),
                            (1.25, '1.25x'),
                            (1.5, '1.5x'),
                            (2.0, '2x'),
                          ],
                        );
                        if (v != null) store.setSpeed(v);
                      },
                    ),
                    _Row(
                      icon: CupertinoIcons.waveform,
                      title: 'Haptics',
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
                      title: 'Clear Cache',
                      destructive: true,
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
                      title: 'Clear Search History',
                      destructive: true,
                      value: '${store.searches.length}',
                      onTap: () => _confirm(
                        context,
                        'Clear search history?',
                        store.clearSearches,
                      ),
                    ),
                    _Row(
                      icon: CupertinoIcons.clock,
                      title: 'Clear Watch History',
                      destructive: true,
                      value: '${store.history.length}',
                      onTap: () => _confirm(
                        context,
                        'Clear watch history?',
                        store.clearHistory,
                      ),
                    ),
                    _Row(
                      icon: CupertinoIcons.heart,
                      title: 'Clear Favorites',
                      destructive: true,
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
      padding: const EdgeInsets.only(bottom: 18),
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
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Red is reserved for destructive rows; everything else is
  /// black/white/grey.
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      semanticLabel: title,
      pressedScale: 1,
      haptic: Haptic.selection,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: N.fill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 17,
                color: destructive ? N.red : N.text,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: N.label.copyWith(fontSize: 16)),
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
                CupertinoIcons.chevron_right,
                size: 14,
                color: N.faint,
              ),
          ],
        ),
      ),
    );
  }
}
