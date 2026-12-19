import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'app_theme.dart';
import 'models/video_item.dart';
import 'services/http_client.dart';
import 'services/search_service.dart';
import 'services/storage_service.dart';
import 'services/stream_extractor.dart';
import 'widgets/state_views.dart';

/// Vertical shorts feed (idea parity): full-screen paging, autoplay,
/// like/save, seen tracking, double-tap like.
class ReelsPage extends StatefulWidget {
  const ReelsPage({super.key});
  @override
  State<ReelsPage> createState() => _ReelsPageState();
}

class _ReelsPageState extends State<ReelsPage> {
  List<VideoItem> _videos = [];
  bool _loading = true;
  int _index = 0;
  StreamSubscription<List<VideoItem>>? _sub;

  @override
  void initState() { super.initState(); _load(); }
  void _load() {
    _sub?.cancel();
    _sub = SearchService.instance.searchStream('feet').listen((list) {
      if (!mounted) return;
      setState(() { _videos = list; _loading = false; });
    }, onDone: () { if (mounted) setState(() => _loading = false); });
  }
  @override
  void dispose() { _sub?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (_loading && _videos.isEmpty) return const Center(child: Spinner());
    if (_videos.isEmpty) {
      return EmptyView(icon: CupertinoIcons.play_rectangle, title: 'No reels yet',
          message: 'Pull again in a moment.', actionLabel: 'Retry', onAction: _load);
    }
    return PageView.builder(
      scrollDirection: Axis.vertical,
      itemCount: _videos.length,
      onPageChanged: (i) {
        setState(() => _index = i);
        StorageService.instance.markReelSeen(_videos[i]);
      },
      itemBuilder: (_, i) => _ReelView(video: _videos[i], active: i == _index),
    );
  }
}

class _ReelView extends StatefulWidget {
  const _ReelView({required this.video, required this.active});
  final VideoItem video;
  final bool active;
  @override
  State<_ReelView> createState() => _ReelViewState();
}

class _ReelViewState extends State<_ReelView> {
  VideoPlayerController? _c;
  bool _started = false;

  @override
  void didUpdateWidget(_ReelView old) {
    super.didUpdateWidget(old);
    if (widget.active && !_started) _start();
    if (!widget.active) _c?.pause();
    if (widget.active && _c != null) _c!.play();
  }
  @override
  void initState() { super.initState(); if (widget.active) _start(); }

  Future<void> _start() async {
    _started = true;
    final res = await StreamExtractor.resolve(widget.video.url);
    if (!mounted || res.streams.isEmpty) return;
    final c = VideoPlayerController.networkUrl(Uri.parse(res.streams.first),
        httpHeaders: noirHeaders(widget.video.url));
    _c = c;
    await c.initialize();
    await c.setLooping(true);
    if (mounted && widget.active) { await c.play(); setState(() {}); }
  }
  @override
  void dispose() { _c?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    final c = _c;
    return GestureDetector(
      onDoubleTap: () => store.toggleReelFav(widget.video),
      onTap: () {
        if (c == null) return;
        c.value.isPlaying ? c.pause() : c.play();
        setState(() {});
      },
      child: Stack(fit: StackFit.expand, children: [
        ColoredBox(color: Colors.black),
        if (c != null && c.value.isInitialized)
          FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge,
              child: SizedBox(width: c.value.size.width, height: c.value.size.height,
                  child: VideoPlayer(c)))
        else if (widget.video.thumb.isNotEmpty)
          CachedNetworkImage(imageUrl: widget.video.thumb, fit: BoxFit.cover,
              httpHeaders: noirHeaders(widget.video.url))
        else
          const Center(child: Spinner()),
        Positioned(left: 16, right: 84, bottom: 110,
          child: Text(widget.video.title, maxLines: 3, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))),
        Positioned(right: 14, bottom: 110,
          child: ListenableBuilder(listenable: store, builder: (_, __) {
            final fav = store.isReelFav(widget.video);
            return Column(children: [
              IconButton(
                icon: Icon(fav ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                    color: fav ? AppColors.accent : Colors.white, size: 30),
                onPressed: () => store.toggleReelFav(widget.video)),
              IconButton(
                icon: const Icon(CupertinoIcons.arrow_down_circle, color: Colors.white, size: 30),
                onPressed: () => store.notify('Saved from reels')),
            ]);
          })),
      ]),
    );
  }
}
