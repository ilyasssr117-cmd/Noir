import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../models/video_item.dart';
import 'video_card.dart';

class VideoGrid extends StatelessWidget {
  const VideoGrid({super.key, required this.videos, this.bottomPadding = 120});
  final List<VideoItem> videos;
  final double bottomPadding;
  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      physics: nativeScrollPhysics(context, alwaysScrollable: true),
      padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.md, context.hMargin, bottomPadding),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: videoGridColumns(context),
        mainAxisSpacing: 14, crossAxisSpacing: 14,
        childAspectRatio: VideoCardMetrics.gridAspect,
      ),
      itemCount: videos.length,
      itemBuilder: (_, i) => VideoCard(video: videos[i], related: videos),
    );
  }
}
