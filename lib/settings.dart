import 'package:cupertino_ui/cupertino_ui.dart';
// ScrollCacheExtent is not re-exported by cupertino_ui on Flutter 3.47.7 (CI),
// so import it explicitly; locally cupertino_ui re-exports it.
// ignore: unnecessary_import
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:material_ui/material_ui.dart';

import 'cache.dart';
import 'search.dart';
import 'store.dart';
import 'theme.dart';
import 'touch.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  final bool active;

  /// Shell-owned; see HomePage.scrollController.
  final ScrollController? scrollController;
  const SettingsPage({super.key, this.active = true, this.scrollController});

  /// Bumped after Clear Cache so the size row recomputes instead of
  /// keeping the stale FutureBuilder snapshot.
  static final ValueNotifier<int> _cacheTick = ValueNotifier(0);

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
          controller: scrollController,
          primary: false,
          physics: scrollPhysics,
          scrollCacheExtent: const ScrollCacheExtent.pixels(700),
          slivers: [
            navBar(context, 'Settings', grouped: true),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(m, 8, m, context.dockInset),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _Group('Appearance', [
                    _Row(
                      icon: CupertinoIcons.circle_lefthalf_fill,
                      title: 'Appearance',
                      subtitle: 'System, Dark or Light',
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
                    // One control for the two overlapping autoplay
                    // toggles: they were never independent choices.
                    _Row(
                      icon: CupertinoIcons.play_fill,
                      title: 'Autoplay',
                      subtitle: 'When a video opens',
                      value: !store.autoplay
                          ? 'Off'
                          : store.autoplayNext
                          ? 'On + Next'
                          : 'On',
                      onTap: () async {
                        final v = await showPicker<String>(
                          context,
                          title: 'Autoplay',
                          selected: !store.autoplay
                              ? 'off'
                              : store.autoplayNext
                              ? 'next'
                              : 'on',
                          options: const [
                            ('off', 'Off'),
                            ('on', 'Play on open'),
                            ('next', 'Play on open + next'),
                          ],
                        );
                        if (v == null) return;
                        store.setAutoplay(v != 'off');
                        store.setAutoplayNext(v == 'next');
                      },
                    ),
                    _Row(
                      icon: CupertinoIcons.slider_horizontal_3,
                      title: 'Quality',
                      subtitle: 'Preferred stream quality',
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
                      subtitle: 'Default playback speed',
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
                      subtitle: 'Vibrate on taps',
                      onTap: () => store.setHaptics(!store.haptics),
                      trailing: CupertinoSwitch(
                        activeTrackColor: N.red,
                        inactiveTrackColor: N.surface2,
                        value: store.haptics,
                        onChanged: (v) {
                          store.setHaptics(v);
                          if (v) Haptics.play(Haptic.medium);
                        },
                      ),
                    ),
                  ]),
                  _Group('Storage & Data', [
                    _Row(
                      icon: CupertinoIcons.trash,
                      title: 'Clear Cache',
                      subtitle: 'Images and saved lists',
                      destructive: true,
                      trailing: ValueListenableBuilder<int>(
                        valueListenable: _cacheTick,
                        builder: (_, __, ___) => FutureBuilder<int>(
                          future: cacheSizeBytes(),
                          builder: (_, snap) => Text(
                            snap.hasData ? formatCacheSize(snap.data!) : '',
                            style: TextStyle(fontSize: 15, color: N.sub),
                          ),
                        ),
                      ),
                      onTap: () async {
                        PaintingBinding.instance.imageCache.clear();
                        PaintingBinding.instance.imageCache.clearLiveImages();
                        await Search.instance.clearCache();
                        await clearAllCaches();
                        _cacheTick.value++;
                        if (context.mounted) {
                          toast(context, 'Cache cleared', aboveDock: true);
                        }
                      },
                    ),
                    _Row(
                      icon: CupertinoIcons.search,
                      title: 'Clear Search History',
                      subtitle: 'Recent searches on this device',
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
                      subtitle: 'Videos you opened',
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
                      subtitle: 'Saved favorite videos',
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
                  const SizedBox(height: 6),
                  Center(child: Text('Version 1.0.0', style: N.caption)),
                  const SizedBox(height: 40),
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
          Divider(height: 0.5, thickness: 0.5, indent: 58, color: N.line),
        );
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
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 29,
              height: 29,
              decoration: BoxDecoration(
                color: N.red.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 17, color: N.red),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: N.label),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: N.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              Text(value!, style: TextStyle(fontSize: 15, color: N.sub)),
              const SizedBox(width: 6),
            ],
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Icon(CupertinoIcons.chevron_right, size: 14, color: N.faint),
          ],
        ),
      ),
    );
  }
}
