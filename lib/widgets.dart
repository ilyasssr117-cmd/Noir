import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
      httpHeaders: headers(video.referer.isEmpty ? video.url : video.referer,
          forUrl: video.thumb),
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
                Text(label),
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
        padding:
            EdgeInsets.fromLTRB(context.margin, top, context.margin, bottom),
        child: Text(text, style: N.head),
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
  const VideoCard(
      {super.key,
      required this.video,
      this.related = const [],
      this.memWidth = 520});
  final VideoItem video;
  final List<VideoItem> related;
  final int memWidth;

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    return Tap(
      pressedOpacity: 0.7,
      onTap: () => Navigator.of(context).push(
        pageRoute(context, (_) => WatchPage(video: video, related: related)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(N.rCard),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  VideoThumb(video: video, memWidth: memWidth),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: DurationBadge(text: video.duration),
                  ),
                  Positioned(
                    right: 2,
                    top: 2,
                    child: ListenableBuilder(
                      listenable: store,
                      builder: (_, __) {
                        final fav = store.isFav(video);
                        return Semantics(
                          button: true,
                          label: fav
                              ? 'Remove from favorites'
                              : 'Add to favorites',
                          child: Tap(
                            onTap: () {
                              if (store.haptics) HapticFeedback.lightImpact();
                              store.toggleFav(video);
                            },
                            child: Container(
                              width: 30,
                              height: 30,
                              margin: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.38),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                fav
                                    ? CupertinoIcons.heart_fill
                                    : CupertinoIcons.heart,
                                size: 18,
                                color: fav ? N.red : Colors.white,
                                shadows: const [
                                  Shadow(color: Colors.black54, blurRadius: 6),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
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
  });
  final List<VideoItem> videos;
  final List<VideoItem>? related;
  final double top;
  @override
  Widget build(BuildContext context) {
    final shown = videos.where((v) => v.thumb.trim().isNotEmpty).toList();
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        context.margin,
        top,
        context.margin,
        context.dockInset,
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
            width: 148,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(N.rCard),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    VideoThumb(video: video, memWidth: 450),
                    Positioned(
                      right: 5,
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
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: N.card,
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

/// Featured hero, NOIR's take on the reference layout: large artwork,
/// gradient scrim, brand pill, overline, title, real duration metadata,
/// red Play + glass Details. Details opens a real sheet (favorite/play).
class FeaturedHero extends StatelessWidget {
  const FeaturedHero({
    super.key,
    required this.video,
    required this.category,
    required this.related,
  });
  final VideoItem video;
  final String category;
  final List<VideoItem> related;

  void _play(BuildContext context) => Navigator.of(context).push(
        pageRoute(context, (_) => WatchPage(video: video, related: related)),
      );

  void _details(BuildContext context) {
    final store = Store.instance;
    showCupertinoModalPopup<void>(
      context: context,
      builder: (c) => CupertinoActionSheet(
        title: Text(video.title),
        message: Text('$category · ${video.duration}'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(c);
              _play(context);
            },
            child: const Text('Play'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              store.toggleFav(video);
              Navigator.pop(c);
            },
            child: Text(store.isFav(video)
                ? 'Remove from Favorites'
                : 'Add to Favorites'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.margin;
    final w = MediaQuery.sizeOf(context).width - m * 2;
    final h = (w * 1.08).clamp(340.0, 470.0);
    return Padding(
      padding: EdgeInsets.fromLTRB(m, 6, m, 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: h,
          child: Stack(
            fit: StackFit.expand,
            children: [
              VideoThumb(video: video, memWidth: 900),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x33000000),
                      Color(0x00000000),
                      Color(0xB3000000),
                      Color(0xF2000000),
                    ],
                    stops: [0, 0.35, 0.72, 1],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                top: 14,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                      width: 0.5,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.play_fill, size: 12, color: N.red),
                      SizedBox(width: 7),
                      Text(
                        'NOIR',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('●  FEATURED · ${category.toUpperCase()}',
                        style: N.overline),
                    const SizedBox(height: 8),
                    Text(
                      video.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        height: 1.12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${video.duration}  ·  Video',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: NoirButton(
                            label: 'Play',
                            icon: CupertinoIcons.play_fill,
                            onPressed: () => _play(context),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: NoirButton(
                            label: 'Details',
                            icon: CupertinoIcons.info_circle,
                            style: NoirButtonStyle.secondary,
                            onPressed: () => _details(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
