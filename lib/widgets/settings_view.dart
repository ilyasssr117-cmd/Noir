import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_theme.dart';
import '../library_page.dart';
import '../services/search_service.dart';
import '../services/storage_service.dart';
import 'glass.dart';
import 'noir_logo.dart';

/// Settings, same grouped structure as the reference (Appearance /
/// Content / Playback & feedback / Storage / Privacy) and beyond it:
/// player fit + speed, library counts, granular clears, gestures help.
class SettingsView extends StatelessWidget {
  const SettingsView({super.key, this.bottomInset = 120});
  final double bottomInset;

  Future<void> _confirm(BuildContext context, String title, String message, VoidCallback onYes) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title), content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
        ],
      ),
    );
    if (yes == true) onYes();
  }

  void _toast(BuildContext context, String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (_, __) {
        final cacheBytes = PaintingBinding.instance.imageCache.currentSizeBytes;
        final cacheMb = (cacheBytes / (1024 * 1024)).toStringAsFixed(1);
        return ListView(
          physics: nativeScrollPhysics(context, alwaysScrollable: true),
          padding: EdgeInsets.fromLTRB(context.hMargin, context.safe.top + Gaps.lg, context.hMargin, bottomInset),
          children: [
            Row(children: [const NoirLogo(size: 40), const SizedBox(width: 12), Text('Settings', style: AppText.display.copyWith(fontSize: 34))]),
            const SizedBox(height: Gaps.lg),
            _Group(title: 'Appearance', children: [
              Padding(
                padding: const EdgeInsets.all(Gaps.md),
                child: _Segmented<String>(
                  value: store.themeMode, onChanged: store.setThemeMode,
                  options: const [('system', 'System'), ('dark', 'Dark'), ('light', 'Light')],
                ),
              ),
              _Row(icon: Icons.blur_on_rounded, color: AppColors.accentPlum,
                  title: 'Blur thumbnails', subtitle: 'Privacy blur on every cover',
                  trailing: _Toggle(value: store.blurThumbs, onChanged: store.setBlur)),
            ]),
            _Group(title: 'Library', children: [
              _Row(icon: Icons.favorite_rounded, color: AppColors.accent,
                  title: 'Favorites', subtitle: '${store.favorites.length} videos',
                  onTap: () => Navigator.of(context).push(adaptivePageRoute(context,
                      builder: (_) => const LibraryPage(favorites: true)))),
              _Row(icon: Icons.history_rounded, color: AppColors.accentRose,
                  title: 'History', subtitle: '${store.history.length} watched',
                  onTap: () => Navigator.of(context).push(adaptivePageRoute(context,
                      builder: (_) => const LibraryPage(favorites: false)))),
            ]),
            _Group(title: 'Playback & feedback', children: [
              _Row(icon: Icons.play_circle_rounded, color: AppColors.accentStrong,
                  title: 'Autoplay', subtitle: 'Start playing when a video opens',
                  trailing: _Toggle(value: store.autoplay, onChanged: store.setAutoplay)),
              _Row(icon: Icons.skip_next_rounded, color: AppColors.accentStrong,
                  title: 'Autoplay next video', subtitle: 'Continue with the next one when a video ends',
                  trailing: _Toggle(value: store.autoplayNext, onChanged: store.setAutoplayNext)),
              _Row(icon: Icons.high_quality_rounded, color: AppColors.accentRose,
                  title: 'Quality', subtitle: store.quality,
                  onTap: () {
                    const order = ['auto', 'high', 'low'];
                    store.setQuality(order[(order.indexOf(store.quality) + 1) % order.length]);
                  }),
              _Row(icon: Icons.speed_rounded, color: AppColors.accentPlum,
                  title: 'Default speed', subtitle: '${store.speed}x',
                  onTap: () {
                    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
                    final i = speeds.indexWhere((s) => s == store.speed);
                    store.setSpeed(speeds[(i + 1) % speeds.length]);
                  }),
              _Row(icon: Icons.fullscreen_rounded, color: AppColors.accent,
                  title: 'Fullscreen fit',
                  subtitle: store.fitCover ? 'Fill screen (cover, cropped)' : 'Fit screen (contain, never stretched)',
                  onTap: () => store.setFitCover(!store.fitCover)),
              _Row(icon: Icons.volume_up_rounded, color: AppColors.accentRose,
                  title: 'Preview sound', subtitle: 'Play sound when you hold a video to preview it',
                  trailing: _Toggle(value: store.previewSound, onChanged: store.setPreviewSound)),
              _Row(icon: Icons.vibration_rounded, color: AppColors.accentPlum,
                  title: 'Haptic feedback', subtitle: 'Vibrate on taps and long-press',
                  trailing: _Toggle(value: store.haptics, onChanged: (v) {
                    store.setHaptics(v);
                    if (v) HapticFeedback.mediumImpact();
                  })),
            ]),
            _Group(title: 'Downloads & notifications', children: [
              _Row(icon: Icons.picture_in_picture_alt_rounded, color: AppColors.accent,
                  title: 'Mini player', subtitle: 'Keep playing in a floating card',
                  trailing: _Toggle(value: store.miniPlayerEnabled, onChanged: store.setMiniPlayer)),
              _Row(icon: Icons.notifications_rounded, color: AppColors.accentRose,
                  title: 'Notifications', subtitle: 'Download and library updates',
                  trailing: _Toggle(value: store.notificationsEnabled, onChanged: store.setNotifications)),
              _Row(icon: Icons.wifi_rounded, color: AppColors.accentPlum,
                  title: 'Downloads on Wi-Fi only', subtitle: 'Save mobile data',
                  trailing: _Toggle(value: store.downloadWifiOnly, onChanged: store.setDownloadWifiOnly)),
            ]),
            _Group(title: 'Storage', children: [
              _Row(icon: Icons.cleaning_services_rounded, color: AppColors.accentPlum,
                  title: 'Clear cache', subtitle: 'Images and saved lists · $cacheMb MB',
                  onTap: () {
                    PaintingBinding.instance.imageCache.clear();
                    PaintingBinding.instance.imageCache.clearLiveImages();
                    SearchService.instance.clearCache();
                    _toast(context, 'Cache cleared');
                  }),
              _Row(icon: Icons.search_off_rounded, color: AppColors.accentMuted,
                  title: 'Clear search history', subtitle: '${store.searches.length} searches',
                  onTap: () => _confirm(context, 'Clear search history?', 'Recent searches will be removed.',
                      () { store.clearSearches(); _toast(context, 'Search history cleared'); })),
              _Row(icon: Icons.history_toggle_off_rounded, color: AppColors.error,
                  title: 'Clear watch history', subtitle: 'History list and resume points', destructive: true,
                  onTap: () => _confirm(context, 'Clear watch history?', 'Watched videos will be removed.',
                      () { store.clearHistory(); _toast(context, 'Watch history cleared'); })),
              _Row(icon: Icons.heart_broken_rounded, color: AppColors.error,
                  title: 'Clear favorites', subtitle: '${store.favorites.length} videos', destructive: true,
                  onTap: () => _confirm(context, 'Clear favorites?', 'All favorites will be removed.',
                      () { store.clearFavorites(); _toast(context, 'Favorites cleared'); })),
            ]),
            _Group(title: 'Privacy & help', children: [
              _Row(icon: Icons.touch_app_outlined, color: AppColors.accentMuted,
                  title: 'Player gestures', subtitle: 'How fullscreen controls work',
                  onTap: () => showDialog<void>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Player gestures'),
                          content: const Text(
                            '• Tap: show / hide controls\n\n'
                            '• Double-tap left / right: seek −10s / +10s\n\n'
                            '• Long-press: 2x speed while held\n\n'
                            '• Drag up/down right side: volume\n\n'
                            '• Drag up/down left side: brightness\n\n'
                            '• Drag left/right: scrub\n\n'
                            '• Swipe down: exit fullscreen'),
                          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Got it'))],
                        ),
                      )),
              _Row(icon: Icons.info_outline_rounded, color: AppColors.accentMuted,
                  title: 'About NOIR', subtitle: 'Version 1.0.0 · Everything. One place.'),
            ]),
            const SizedBox(height: Gaps.xl),
            Center(child: Text('NOIR', style: TextStyle(
                color: AppColors.textTertiary, letterSpacing: 4, fontWeight: FontWeight.w900))),
          ],
        );
      },
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 1, thickness: 0.5, indent: 56, color: AppColors.outline));
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Gaps.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, Gaps.sm),
          child: Text(title.toUpperCase(), style: AppText.overline),
        ),
        GlassSurface(
          borderRadius: Radii.card,
          sigma: 18,
          child: Column(children: rows),
        ),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.color, required this.title,
      this.subtitle, this.onTap, this.trailing, this.destructive = false});
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;
  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Gaps.md, vertical: 2),
      leading: Container(
        width: 34, height: 34,
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0.14)]), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withValues(alpha: 0.35))),
        child: Icon(icon, size: 19, color: color),
      ),
      title: Text(title, style: AppText.label.copyWith(color: destructive ? AppColors.error : null)),
      subtitle: subtitle == null ? null : Text(subtitle!, style: AppText.caption),
      trailing: trailing ?? (onTap == null ? null
          : Icon(CupertinoIcons.chevron_right, size: 16, color: AppColors.textTertiary)),
      onTap: onTap,
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) =>
      Switch.adaptive(value: value, onChanged: onChanged, activeTrackColor: AppColors.accentStrong);
}

class _Segmented<T extends Object> extends StatelessWidget {
  const _Segmented({required this.value, required this.onChanged, required this.options});
  final T value;
  final ValueChanged<T> onChanged;
  final List<(T, String)> options;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.surfaceHigh, borderRadius: BorderRadius.circular(Radii.button)),
      child: Row(children: [
        for (final (v, label) in options)
          Expanded(child: GestureDetector(
            onTap: () => onChanged(v),
            child: AnimatedContainer(
              duration: Motion.normal,
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: v == value ? AppColors.accentStrong : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                boxShadow: v == value
                    ? [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 8, offset: const Offset(0, 2))]
                    : null,
              ),
              child: Center(child: Text(label, style: TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 13,
                  color: v == value ? Colors.white : AppColors.textTertiary))),
            ),
          )),
      ]),
    );
  }
}
