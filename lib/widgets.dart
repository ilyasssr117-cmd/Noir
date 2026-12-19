import 'package:cached_network_image/cached_network_image.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
// ScrollCacheExtent is not re-exported by cupertino_ui on Flutter 3.47.7 (CI),
// so import it explicitly; locally cupertino_ui re-exports it.
// ignore: unnecessary_import
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:material_ui/material_ui.dart';

import 'buttons.dart';
import 'cache.dart';
import 'models.dart';
import 'net.dart';
import 'store.dart';
import 'theme.dart';
import 'watch.dart';

/// NOIR mark: a bold N cut by a play triangle, signal red on black.
/// Geometric, flat, no glow.
class NoirMark extends StatelessWidget {
  const NoirMark({super.key, this.size = 36});
  final double size;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0A0B),
        borderRadius: BorderRadius.circular(size * 0.26),
        border: Border.all(color: N.line),
      ),
      child: CustomPaint(painter: _MarkPainter()),
    );
  }
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final paint = Paint()..color = N.red;
    // N: left stem, diagonal, right stem.
    final stem = w * 0.13;
    final top = h * 0.24, bottom = h * 0.76, left = w * 0.24, right = w * 0.76;
    canvas.drawRect(Rect.fromLTRB(left, top, left + stem, bottom), paint);
    canvas.drawRect(Rect.fromLTRB(right - stem, top, right, bottom), paint);
    final diag = Path()
      ..moveTo(left, top)
      ..lineTo(left + stem, top)
      ..lineTo(right, bottom)
      ..lineTo(right - stem, bottom)
      ..close();
    canvas.drawPath(diag, paint);
    // Play triangle cut into the diagonal, in background black.
    final cx = w * 0.5, cy = h * 0.5, tw = w * 0.16, th = h * 0.20;
    final tri = Path()
      ..moveTo(cx - tw * 0.4, cy - th / 2)
      ..lineTo(cx - tw * 0.4, cy + th / 2)
      ..lineTo(cx + tw * 0.75, cy)
      ..close();
    canvas.drawPath(tri, Paint()..color = const Color(0xFF0A0A0B));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.mark = 34});
  final double mark;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NoirMark(size: mark),
        const SizedBox(width: 10),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'NOIR',
                style: TextStyle(
                  fontSize: mark * 0.62,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 3,
                  color: N.text,
                ),
              ),
              TextSpan(
                text: '.',
                style: TextStyle(
                  fontSize: mark * 0.62,
                  fontWeight: FontWeight.w800,
                  color: N.red,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class VideoThumb extends StatelessWidget {
  const VideoThumb({super.key, required this.video, this.memWidth = 520});
  final VideoItem video;
  final int memWidth;
  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: video.thumb,
      httpHeaders: headers(
        video.referer.isEmpty ? video.url : video.referer,
        forUrl: video.thumb,
      ),
      fit: BoxFit.cover,
      cacheManager: NoirImageCache.instance,
      // Decode at display size (RAM) and store a resized copy (disk).
      memCacheWidth: memWidth,
      maxWidthDiskCache: 800,
      filterQuality: FilterQuality.medium,
      // Soft fade-in instead of a pop; no fade for images already cached.
      fadeInDuration: const Duration(milliseconds: 180),
      fadeOutDuration: Duration.zero,
      placeholderFadeInDuration: Duration.zero,
      placeholder: (_, __) => ColoredBox(color: N.surface2),
      errorWidget: (_, __, ___) => ColoredBox(
        color: N.surface2,
        child: Icon(CupertinoIcons.play_rectangle, color: N.faint, size: 28),
      ),
    );
  }
}

/// Tap target with the iOS press response: content dims while held.
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedOpacity = 0.55,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedOpacity;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      child: AnimatedOpacity(
        opacity: _down ? widget.pressedOpacity : 1,
        duration: const Duration(milliseconds: 90),
        child: widget.child,
      ),
    );
  }
}

/// Plain icon button (no circle, no ripple) with a 44pt hit area.
class Glyph extends StatelessWidget {
  const Glyph(
    this.icon, {
    super.key,
    required this.onTap,
    this.size = 22,
    this.color = Colors.white,
    this.label,
  });
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final Color color;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final pad = size >= 44 ? 4.0 : (44 - size) / 2;
    return Semantics(
      button: true,
      label: label,
      child: Tap(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Icon(icon, size: size, color: color),
        ),
      ),
    );
  }
}

/// iOS action-sheet picker. Returns the chosen value, or null if cancelled.
Future<T?> showPicker<T>(
  BuildContext context, {
  required String title,
  required List<(T, String)> options,
  T? selected,
}) {
  return showCupertinoModalPopup<T>(
    context: context,
    builder: (c) => CupertinoActionSheet(
      title: Text(title),
      actions: [
        for (final (v, label) in options)
          CupertinoActionSheetAction(
            isDefaultAction: v == selected,
            onPressed: () => Navigator.pop(c, v),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Checkmark slot keeps labels centered whether or
                // not this row is the current value.
                SizedBox(
                  width: 28,
                  child: v == selected
                      ? const Icon(CupertinoIcons.checkmark, size: 18)
                      : null,
                ),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 28),
              ],
            ),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(c),
        child: const Text('Cancel'),
      ),
    ),
  );
}

class DurationBadge extends StatelessWidget {
  const DurationBadge({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        height: 1.2,
        fontWeight: FontWeight.w600,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
  );
}

/// Section heading: 22pt bold, like Apple Music / App Store shelves.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.top = 18, this.bottom = 10});
  final String text;
  final double top, bottom;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(context.margin, top, context.margin, bottom),
    child: Row(
      children: [
        Container(
          width: 3,
          height: 16,
          decoration: BoxDecoration(
            color: N.red,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(text, style: N.head),
      ],
    ),
  );
}

/// Height of two title lines at the user's text scale.
double _titleBlock(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(14) * 1.25 * 2 + 2;

/// Full height of a video cell of width [w]: 16:9 thumb + gap + 2 title lines.
/// Scales with Dynamic Type so titles never clip or overflow.
double cellHeight(BuildContext context, double w) =>
    w * 9 / 16 + 8 + _titleBlock(context);

/// Grid delegate with a fixed cell height that follows width and text scale.
SliverGridDelegate videoGridDelegate(BuildContext context) {
  const gap = 12.0;
  final inner = MediaQuery.sizeOf(context).width - context.margin * 2;
  final cols = inner >= 900
      ? 4
      : inner >= 560
      ? 3
      : 2;
  final cellW = (inner - gap * (cols - 1)) / cols;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: cols,
    mainAxisSpacing: 18,
    crossAxisSpacing: gap,
    mainAxisExtent: cellHeight(context, cellW),
  );
}

class VideoCard extends StatelessWidget {
  const VideoCard({
    super.key,
    required this.video,
    this.related = const [],
    this.memWidth = 520,
  });
  final VideoItem video;
  final List<VideoItem> related;
  final int memWidth;

  void _open(BuildContext context) {
    Navigator.of(context).push(
      pageRoute(context, (_) => WatchPage(video: video, related: related)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    return Tap(
      pressedOpacity: 0.7,
      onTap: () => _open(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Isolate the artwork: image decode/fade must not repaint
          // neighbouring cells while scrolling.
          RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(N.rCard),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    VideoThumb(video: video, memWidth: memWidth),
                    PositionedDirectional(
                      end: 6,
                      bottom: 6,
                      child: DurationBadge(text: video.duration),
                    ),
                    if (store.progressOf(video) > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: store.progressOf(video),
                          minHeight: 3,
                          color: N.red,
                          backgroundColor: Colors.black38,
                        ),
                      ),
                    // Hairline edge, as on system artwork.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(N.rCard),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                              width: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            video.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: N.card,
          ),
        ],
      ),
    );
  }
}

class VideoGrid extends StatelessWidget {
  const VideoGrid({super.key, required this.videos, this.related});
  final List<VideoItem> videos;
  final List<VideoItem>? related;
  @override
  Widget build(BuildContext context) {
    final shown = videos.where((v) => v.thumb.trim().isNotEmpty).toList();
    return GridView.builder(
      physics: scrollPhysics,
      // ~1.5 screens of pre-built cells: smooth fast scroll without
      // decoding the whole feed into memory.
      scrollCacheExtent: const ScrollCacheExtent.pixels(700),
      padding: EdgeInsets.fromLTRB(
        context.margin,
        12,
        context.margin,
        context.dockInset,
      ),
      gridDelegate: videoGridDelegate(context),
      itemCount: shown.length,
      itemBuilder: (_, i) =>
          VideoCard(video: shown[i], related: related ?? shown),
    );
  }
}

class SliverVideoGrid extends StatelessWidget {
  const SliverVideoGrid({
    super.key,
    required this.videos,
    this.related,
    this.top = 0,
    this.bottom,
  });
  final List<VideoItem> videos;
  final List<VideoItem>? related;
  final double top;

  /// Bottom padding; null keeps the full dock clearance. Pass a small
  /// value when a PageBar follows — the bar carries the clearance.
  final double? bottom;
  @override
  Widget build(BuildContext context) {
    final shown = videos.where((v) => v.thumb.trim().isNotEmpty).toList();
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        context.margin,
        top,
        context.margin,
        bottom ?? context.dockInset,
      ),
      sliver: SliverGrid.builder(
        gridDelegate: videoGridDelegate(context),
        itemCount: shown.length,
        itemBuilder: (_, i) =>
            VideoCard(video: shown[i], related: related ?? shown),
      ),
    );
  }
}

class VideoRow extends StatelessWidget {
  const VideoRow({super.key, required this.video, this.related = const []});
  final VideoItem video;
  final List<VideoItem> related;
  @override
  Widget build(BuildContext context) {
    return Tap(
      pressedOpacity: 0.7,
      onTap: () => Navigator.of(context).pushReplacement(
        pageRoute(context, (_) => WatchPage(video: video, related: related)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 128,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(N.rCard),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    VideoThumb(video: video, memWidth: 450),
                    PositionedDirectional(
                      end: 5,
                      bottom: 5,
                      child: DurationBadge(text: video.duration),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                video.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: N.card.copyWith(fontSize: 13.5, height: 1.25),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Empty state in the system style: quiet icon, bold title, plain text.
class Empty extends StatelessWidget {
  const Empty({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    this.action,
    this.onAction,
    this.inDock = true,
  });
  final IconData icon;
  final String title;
  final String? hint;
  final String? action;
  final VoidCallback? onAction;

  /// True on the main tabs (reserves room for the tab bar); false inside a
  /// small box such as the video surface.
  final bool inDock;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          32,
          inDock ? 24 : 8,
          32,
          inDock ? context.dockInset : 8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: inDock ? 44 : 28, color: N.faint),
            SizedBox(height: inDock ? 14 : 6),
            Text(
              title,
              style: N.head.copyWith(fontSize: inDock ? 20 : 16),
              textAlign: TextAlign.center,
            ),
            if (hint != null && inDock) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Text(hint!, style: N.body, textAlign: TextAlign.center),
              ),
            ],
            if (action != null && onAction != null) ...[
              const SizedBox(height: 14),
              NoirButton(
                label: action!,
                style: NoirButtonStyle.secondary,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) =>
      Center(child: CupertinoActivityIndicator(radius: 13, color: N.sub));
}

/// Placeholder grid shown while the first results load: the layout is
/// already in place, so nothing jumps when real cards arrive.
class SliverSkeletonGrid extends StatefulWidget {
  const SliverSkeletonGrid({super.key});
  @override
  State<SliverSkeletonGrid> createState() => _SkeletonState();
}

class _SkeletonState extends State<SliverSkeletonGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect "Reduce Motion": a static placeholder instead of a pulse.
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _bar(double f) => FractionallySizedBox(
    widthFactor: f,
    alignment: Alignment.centerLeft,
    child: Container(
      height: 10,
      decoration: BoxDecoration(
        color: N.surface2,
        borderRadius: BorderRadius.circular(5),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final m = context.margin;
    final pulse = _c.drive(Tween<double>(begin: 0.45, end: 1));
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(m, 0, m, context.dockInset),
      sliver: SliverGrid.builder(
        gridDelegate: videoGridDelegate(context),
        itemCount: 8,
        itemBuilder: (_, __) => FadeTransition(
          opacity: pulse,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: N.surface2,
                    borderRadius: BorderRadius.circular(N.rCard),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _bar(0.92),
              const SizedBox(height: 7),
              _bar(0.55),
            ],
          ),
        ),
      ),
    );
  }
}

/// Numbered pager: 1 2 3 … with prev/next. Only pages known to exist
/// are shown; the current page is highlighted in signal red.
class PageBar extends StatelessWidget {
  const PageBar({
    super.key,
    required this.page,
    required this.maxPage,
    required this.onPage,
  });
  final int page;
  final int maxPage;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    if (maxPage <= 1) return const SizedBox.shrink();
    Widget btn(
      String label,
      int target, {
      bool selected = false,
      bool enabled = true,
    }) {
      return CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(40, 40),
        onPressed: enabled ? () => onPage(target) : null,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? N.redDark : N.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: N.line, width: 0.5),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: selected
                  ? CupertinoColors.white
                  : enabled
                  ? N.text
                  : N.sub,
            ),
          ),
        ),
      );
    }

    final pages = <int>{
      1,
      if (page > 2) page - 1,
      page,
      if (page < maxPage) page + 1,
      maxPage,
    }.toList()..sort();
    return Padding(
      // Bottom padding is the full dock clearance (safe area + dock
      // height + margin) so the pager always sits above the floating
      // dock and stays tappable, never half-hidden behind it.
      padding: EdgeInsets.fromLTRB(
        context.margin,
        18,
        context.margin,
        context.dockInset,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          btn('‹', page - 1, enabled: page > 1),
          for (var i = 0; i < pages.length; i++) ...[
            if (i > 0 && pages[i] > pages[i - 1] + 1)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 2),
                child: Text('…'),
              ),
            btn('${pages[i]}', pages[i], selected: pages[i] == page),
          ],
          btn('›', page + 1, enabled: page < maxPage),
        ],
      ),
    );
  }
}
