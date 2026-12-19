import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'services/download_service.dart';
import 'services/storage_service.dart';
import 'widgets/state_views.dart';
import 'widgets/video_grid.dart';

class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    final dl = DownloadService.instance;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Downloads')),
      body: ListenableBuilder(listenable: Listenable.merge([store, dl]), builder: (_, __) {
        return Column(children: [
          for (final t in dl.tasks.where((t) => !t.done))
            ListTile(
              leading: Icon(t.failed ? CupertinoIcons.exclamationmark_circle
                  : CupertinoIcons.arrow_down_circle, color: AppColors.accentForeground),
              title: Text(t.video.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: t.failed ? const Text('Failed — tap a video to retry')
                  : LinearProgressIndicator(value: t.progress > 0 ? t.progress : null,
                      color: AppColors.accent, backgroundColor: AppColors.surfaceHigh),
            ),
          Expanded(child: store.downloads.isEmpty
              ? const EmptyView(icon: CupertinoIcons.arrow_down_circle,
                  title: 'No downloads', message: 'Downloaded videos live here, offline.')
              : VideoGrid(videos: store.downloads, bottomPadding: 40)),
        ]);
      }),
    );
  }
}
