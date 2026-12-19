import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../models/video_item.dart';
import '../services/http_client.dart';
import '../services/storage_service.dart';
import '../video_details_page.dart';

abstract final class VideoCardMetrics {
  static const double thumbAspect = 16 / 9;
  static const double gridAspect = 0.98;
}

class DurationBadge extends StatelessWidget {
  const DurationBadge({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

class VideoCard extends StatelessWidget {
  const VideoCard({super.key, required this.video, this.related = const []});
  final VideoItem video;
  final List<VideoItem> related;

  void _open(BuildContext context) => Navigator.of(context).push(
        adaptivePageRoute(context, builder: (_) => VideoDetailsPage(video: video, related: related)),
      );

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return GestureDetector(
      onTap: () => _open(context),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: AppColors.outline),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.card),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(
              aspectRatio: VideoCardMetrics.thumbAspect,
              child: Stack(fit: StackFit.expand, children: [
                if (video.thumb.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: video.thumb,
                    httpHeaders: noirHeaders(video.referer.isEmpty ? video.url : video.referer),
                    fit: BoxFit.cover,
                    placeholder: (_, __) => ColoredBox(color: AppColors.surfaceHigh),
                    errorWidget: (_, __, ___) => _placeholder(),
                  )
                else
                  _placeholder(),
                if (store.blurThumbs)
                  BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: ColoredBox(color: Colors.black.withValues(alpha: 0.15))),
                if (store.progressOf(video) > 0)
                  Positioned(left: 0, right: 0, bottom: 0,
                    child: LinearProgressIndicator(value: store.progressOf(video), minHeight: 3,
                        color: AppColors.accent, backgroundColor: Colors.black38)),
                Positioned(right: 8, bottom: 8, child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (video.duration.isNotEmpty) DurationBadge(text: video.duration),
                ])),
                Positioned(
                  right: 6, top: 6,
                  child: ListenableBuilder(
                    listenable: store,
                    builder: (_, __) {
                      final fav = store.isFav(video);
                      return GestureDetector(
                        onTap: () => store.toggleFav(video),
                        child: AnimatedContainer(
                          duration: Motion.normal,
                          width: 34, height: 34,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: fav ? 0.65 : 0.45),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(fav ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                              size: 17, color: fav ? AppColors.accent : Colors.white),
                        ),
                      );
                    },
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.cardTitle),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _placeholder() => ColoredBox(
        color: AppColors.surfaceHigh,
        child: Icon(CupertinoIcons.play_rectangle, color: AppColors.textTertiary, size: 36),
      );
}

/// Horizontal row card used in Up next / continue rows.
class VideoRow extends StatelessWidget {
  const VideoRow({super.key, required this.video, this.related = const []});
  final VideoItem video;
  final List<VideoItem> related;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).pushReplacement(
          adaptivePageRoute(context, builder: (_) => VideoDetailsPage(video: video, related: related))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 168,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.small),
              child: Stack(fit: StackFit.expand, children: [
                if (video.thumb.isNotEmpty)
                  CachedNetworkImage(imageUrl: video.thumb,
                      httpHeaders: noirHeaders(video.referer.isEmpty ? video.url : video.referer),
                      fit: BoxFit.cover,
                      placeholder: (_, __) => ColoredBox(color: AppColors.surfaceHigh),
                      errorWidget: (_, __, ___) => ColoredBox(color: AppColors.surfaceHigh))
                else
                  ColoredBox(color: AppColors.surfaceHigh),
                if (video.duration.isNotEmpty)
                  Positioned(right: 6, bottom: 6, child: DurationBadge(text: video.duration)),
              ]),
            ),
          ),
        ),
        const SizedBox(width: Gaps.md),
        Expanded(child: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(video.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.cardTitle),
        )),
      ]),
    );
  }
}
