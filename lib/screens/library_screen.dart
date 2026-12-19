import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../widgets/video_card.dart';

class LibraryScreen extends StatelessWidget {
  final bool favorites;
  const LibraryScreen({super.key, required this.favorites});
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(favorites ? 'Favorites' : 'History'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (_, __) {
          final list = favorites ? store.favorites : store.history;
          if (list.isEmpty) {
            return Center(
              child: Text(favorites ? 'No favorites yet' : 'Nothing watched yet',
                  style: const TextStyle(color: Colors.white38)),
            );
          }
          return VideoGrid(videos: list);
        },
      ),
    );
  }
}
