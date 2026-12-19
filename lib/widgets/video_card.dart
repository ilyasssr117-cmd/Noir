import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../models/video_item.dart';
import '../services/http_client.dart';
import '../services/storage_service.dart';
import '../screens/watch_screen.dart';

class VideoCard extends StatelessWidget {
  final VideoItem video;
  final List<VideoItem> related;
  const VideoCard({super.key, required this.video, this.related = const []});

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        CupertinoPageRoute(builder: (_) => WatchScreen(video: video, related: related)),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (video.thumb.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: video.thumb,
                      httpHeaders: noirHeaders(video.referer.isEmpty ? video.url : video.referer),
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: Colors.white10),
                      errorWidget: (_, __, ___) => Container(
                        color: Colors.white10,
                        child: const Icon(CupertinoIcons.play_rectangle, color: Colors.white38, size: 36),
                      ),
                    )
                  else
                    Container(
                      color: Colors.white10,
                      child: const Icon(CupertinoIcons.play_rectangle, color: Colors.white38, size: 36),
                    ),
                  if (store.blurThumbs)
                    BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Container(color: Colors.black.withValues(alpha: 0.15)),
                    ),
                  if (video.duration.isNotEmpty)
                    Positioned(
                      right: 8, bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(video.duration,
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Text(
                video.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, height: 1.25),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VideoGrid extends StatelessWidget {
  final List<VideoItem> videos;
  const VideoGrid({super.key, required this.videos});
  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    final cols = w > 900 ? 4 : (w > 600 ? 3 : 2);
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 110),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.98,
      ),
      itemCount: videos.length,
      itemBuilder: (_, i) => VideoCard(video: videos[i], related: videos),
    );
  }
}
