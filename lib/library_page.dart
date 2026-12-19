import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'services/storage_service.dart';
import 'widgets/state_views.dart';
import 'widgets/video_grid.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key, required this.favorites});
  final bool favorites;
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(favorites ? 'Favorites' : 'History')),
      body: ListenableBuilder(
        listenable: store,
        builder: (_, __) {
          final list = favorites ? store.favorites : store.history;
          if (list.isEmpty) {
            return EmptyView(
              icon: favorites ? CupertinoIcons.heart : CupertinoIcons.clock,
              title: favorites ? 'No favorites yet' : 'Nothing watched yet',
              message: favorites ? 'Tap the heart on any video.' : 'Videos you watch appear here.',
            );
          }
          return VideoGrid(videos: list, bottomPadding: 40);
        },
      ),
    );
  }
}
