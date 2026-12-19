import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../services/http_client.dart';
import '../services/mini_player.dart';
import '../services/storage_service.dart';
import '../video_details_page.dart';
import 'glass.dart';

/// Floating mini player above the dock (idea parity).
class MiniPlayerOverlay extends StatelessWidget {
  const MiniPlayerOverlay({super.key});
  @override
  Widget build(BuildContext context) {
    final mini = MiniPlayerService.instance;
    final store = StorageService.instance;
    return ListenableBuilder(listenable: Listenable.merge([mini, store]), builder: (_, __) {
      final v = mini.video;
      if (v == null || !store.miniPlayerEnabled) return const SizedBox.shrink();
      return Positioned(
        left: 14, right: 14, bottom: context.safe.bottom + 96,
        child: GlassSurface(borderRadius: 20, redGlow: true,
          child: ListTile(
            leading: ClipRRect(borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 72, height: 44,
                child: v.thumb.isEmpty
                    ? ColoredBox(color: AppColors.surfaceHigh)
                    : CachedNetworkImage(imageUrl: v.thumb, fit: BoxFit.cover,
                        httpHeaders: noirHeaders(v.url)))),
            title: Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label),
            subtitle: Text(mini.playing ? 'Playing' : 'Paused', style: AppText.body),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: Icon(mini.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                  color: AppColors.accentForeground), onPressed: mini.toggle),
              IconButton(icon: const Icon(CupertinoIcons.xmark), onPressed: mini.close),
            ]),
            onTap: () => Navigator.of(context).push(adaptivePageRoute(context,
                builder: (_) => VideoDetailsPage(video: v))),
          )),
      );
    });
  }
}
