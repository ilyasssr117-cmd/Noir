import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'models/video_item.dart';
import 'services/search_service.dart';
import 'services/storage_service.dart';
import 'widgets/state_views.dart';
import 'widgets/video_grid.dart';

/// Creator/model page (idea parity): header, follow, their videos via search.
class CreatorPage extends StatefulWidget {
  const CreatorPage({super.key, required this.name});
  final String name;
  @override
  State<CreatorPage> createState() => _CreatorPageState();
}

class _CreatorPageState extends State<CreatorPage> {
  List<VideoItem> _videos = [];
  bool _loading = true;
  StreamSubscription<List<VideoItem>>? _sub;
  @override
  void initState() {
    super.initState();
    _sub = SearchService.instance.searchStream(widget.name).listen((list) {
      if (!mounted) return;
      setState(() { _videos = list; _loading = false; });
    }, onDone: () { if (mounted) setState(() => _loading = false); });
  }
  @override
  void dispose() { _sub?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(widget.name)),
      body: Column(children: [
        Padding(
          padding: EdgeInsets.all(context.hMargin),
          child: Row(children: [
            CircleAvatar(radius: 34, backgroundColor: AppColors.accentSoft,
                child: Text(widget.name.isEmpty ? '?' : widget.name[0].toUpperCase(),
                    style: TextStyle(fontSize: 28, color: AppColors.accentForeground,
                        fontWeight: FontWeight.w800))),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.name, style: AppText.headline),
              Text('${_videos.length} videos found', style: AppText.body),
            ])),
            ListenableBuilder(listenable: store, builder: (_, __) {
              final following = store.isFollowing(widget.name);
              return CupertinoButton(
                color: following ? AppColors.surfaceHigh : AppColors.accentStrong,
                borderRadius: BorderRadius.circular(Radii.pill),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                onPressed: () => store.toggleFollow(widget.name),
                child: Text(following ? 'Following' : 'Follow',
                    style: TextStyle(color: following ? AppColors.textPrimary : Colors.white,
                        fontWeight: FontWeight.w700)),
              );
            }),
          ]),
        ),
        Expanded(child: _loading && _videos.isEmpty
            ? const SkeletonGrid()
            : _videos.isEmpty
                ? const EmptyView(icon: CupertinoIcons.person, title: 'Nothing found')
                : VideoGrid(videos: _videos, bottomPadding: 40)),
      ]),
    );
  }
}
