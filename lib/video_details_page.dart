import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'app_theme.dart';
import 'models/video_item.dart';
import 'player_page.dart';
import 'services/download_service.dart';
import 'services/http_client.dart';
import 'services/mini_player.dart';
import 'services/storage_service.dart';
import 'services/stream_extractor.dart';
import 'widgets/app_button.dart';
import 'widgets/state_views.dart';
import 'widgets/video_card.dart';

/// Watch page (YouTube-style, same structure as reference details):
/// inline player with correct aspect, title, actions, Up next rows.
/// Fullscreen pushes [PlayerPage] sharing the same controller.
class VideoDetailsPage extends StatefulWidget {
  const VideoDetailsPage({super.key, required this.video, this.related = const []});
  final VideoItem video;
  final List<VideoItem> related;
  @override
  State<VideoDetailsPage> createState() => _VideoDetailsPageState();
}

class _VideoDetailsPageState extends State<VideoDetailsPage> {
  VideoPlayerController? _player;
  WebViewController? _web;
  List<String> _streams = [];
  String? _embed;
  int _idx = 0;
  bool _loading = true, _useEmbed = false, _failed = false, _switching = false;

  @override
  void initState() {
    super.initState();
    StorageService.instance.addHistory(widget.video);
    _resolve();
  }

  Future<void> _resolve() async {
    final res = await StreamExtractor.resolve(widget.video.url);
    if (!mounted) return;
    _streams = res.streams;
    _embed = res.embedUrl;
    if (StorageService.instance.quality == 'low') _streams = _streams.reversed.toList();
    if (_streams.isNotEmpty) {
      _play(0);
    } else if (_embed != null) {
      _playEmbed(); // embed = last resort
    } else {
      setState(() { _loading = false; _failed = true; });
    }
  }

  Future<void> _play(int i) async {
    if (_switching) return;
    _switching = true;
    _idx = i;
    final old = _player;
    final c = VideoPlayerController.networkUrl(Uri.parse(_streams[i]),
        httpHeaders: noirHeaders(widget.video.url)); // always Referer
    _player = c;
    c.addListener(() {
      if (!mounted) return;
      if (c.value.hasError && !_switching) _next();
      setState(() {});
    });
    try {
      await c.initialize();
      await c.setPlaybackSpeed(StorageService.instance.speed);
      if (!mounted) return;
      setState(() { _loading = false; _useEmbed = false; });
      if (StorageService.instance.autoplay) c.play();
      c.addListener(_onEnded);
    } catch (_) {
      _switching = false;
      _next();
      return;
    }
    _switching = false;
    await old?.dispose();
  }

  void _onEnded() {
    final c = _player;
    if (c == null || !mounted) return;
    final v = c.value;
    if (v.isInitialized && v.duration > Duration.zero &&
        v.position >= v.duration - const Duration(milliseconds: 400) && !v.isPlaying) {
      if (StorageService.instance.autoplayNext) {
        final rest = widget.related.where((e) => e.key != widget.video.key).toList();
        final next = rest.isEmpty ? null : rest.first;
        if (next != null) {
          Navigator.of(context).pushReplacement(adaptivePageRoute(context,
              builder: (_) => VideoDetailsPage(video: next, related: widget.related)));
        }
      }
    }
  }

  void _next() {
    if (_idx + 1 < _streams.length) {
      _play(_idx + 1);
    } else if (_embed != null && !_useEmbed) {
      _playEmbed();
    } else if (mounted) {
      setState(() { _loading = false; _failed = true; });
    }
  }

  void _playEmbed() {
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(_embed!), headers: noirHeaders(widget.video.url));
    if (mounted) setState(() { _loading = false; _useEmbed = true; });
  }

  Future<void> _fullscreen() async {
    final c = _player;
    if (c == null || !c.value.isInitialized) return;
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PlayerPage(controller: c, title: widget.video.title)));
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _player?.removeListener(_onEnded);
    _player?.dispose();
    super.dispose();
  }

  Widget _surface() {
    if (_loading) return const Center(child: Spinner(size: 40, color: Colors.white));
    if (_failed) {
      return EmptyView(
        icon: CupertinoIcons.exclamationmark_triangle,
        title: 'Could not play this video',
        actionLabel: 'Retry',
        onAction: () { setState(() { _loading = true; _failed = false; }); _resolve(); },
      );
    }
    if (_useEmbed && _web != null) return WebViewWidget(controller: _web!);
    final c = _player;
    if (c == null || !c.value.isInitialized) return const SizedBox.shrink();
    final ar = c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9;
    // Correct aspect: video keeps its own ratio inside a 16/9 stage,
    // letterboxed — never stretched.
    return Stack(alignment: Alignment.center, children: [
      Center(child: AspectRatio(aspectRatio: ar, child: VideoPlayer(c))),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() { c.value.isPlaying ? c.pause() : c.play(); }),
        onDoubleTap: _fullscreen,
        child: AnimatedOpacity(
          opacity: c.value.isPlaying ? 0 : 1, duration: Motion.fade,
          child: const Icon(CupertinoIcons.play_circle_fill, color: Colors.white, size: 64),
        ),
      ),
      Positioned(left: 0, right: 0, bottom: 0, child: Row(children: [
        Expanded(child: VideoProgressIndicator(c, allowScrubbing: true,
            colors: const VideoProgressColors(playedColor: AppColors.accent, bufferedColor: Colors.white38, backgroundColor: Colors.white24))),
        IconButton(
          icon: const Icon(CupertinoIcons.fullscreen, color: Colors.white, size: 20),
          tooltip: 'Fullscreen', onPressed: _fullscreen),
      ])),
      if (c.value.isBuffering) const Spinner(size: 36, color: Colors.white),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    final related = widget.related.where((v) => v.key != widget.video.key).toList();
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('NOIR', style: TextStyle(letterSpacing: 3, fontWeight: FontWeight.w900)),
        actions: [
          ListenableBuilder(listenable: store, builder: (_, __) => IconButton(
            icon: Icon(store.isFav(widget.video) ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                color: store.isFav(widget.video) ? AppColors.accent : null),
            onPressed: () => store.toggleFav(widget.video),
          )),
        ],
      ),
      body: ListView(
        physics: nativeScrollPhysics(context),
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(color: Colors.black, child: _surface())),
          Padding(
            padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.lg, context.hMargin, Gaps.sm),
            child: Text(widget.video.title, style: AppText.headline.copyWith(fontSize: 18)),
          ),
          if (widget.video.duration.isNotEmpty)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.hMargin),
              child: Text(widget.video.duration, style: AppText.caption),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.md, context.hMargin, 0),
            child: Wrap(spacing: Gaps.sm, runSpacing: Gaps.sm, children: [
              AppButton(label: 'Fullscreen', icon: CupertinoIcons.fullscreen,
                  onPressed: (_player?.value.isInitialized ?? false) ? _fullscreen : null),
              AppButton(label: 'Download', icon: CupertinoIcons.arrow_down_circle, filled: false,
                  onPressed: () {
                    DownloadService.instance.download(widget.video);
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Downloading — see Library > Downloads')));
                  }),
              AppButton(label: 'Mini player', icon: CupertinoIcons.rectangle_on_rectangle, filled: false,
                  onPressed: _streams.isEmpty ? null : () {
                    MiniPlayerService.instance.show(widget.video, _streams.first);
                    Navigator.of(context).pop();
                  }),
              AppButton(label: 'Save to collection', icon: CupertinoIcons.collections, filled: false,
                  onPressed: () async {
                    final store2 = StorageService.instance;
                    if (store2.collections.isEmpty) store2.createCollection('Watch later');
                    final name = store2.collections.keys.first;
                    store2.toggleInCollection(name, widget.video);
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Saved to $name')));
                  }),
              if (_streams.length > 1)
                AppButton(label: 'Next quality', icon: CupertinoIcons.slider_horizontal_3, filled: false, onPressed: _next),
            ]),
          ),
          if (related.isNotEmpty) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.xl, context.hMargin, Gaps.md),
              child: Text('Up next', style: AppText.headline),
            ),
            for (final v in related.take(30))
              Padding(
                padding: EdgeInsets.fromLTRB(context.hMargin, 0, context.hMargin, Gaps.lg),
                child: VideoRow(video: v, related: related),
              ),
          ],
        ],
      ),
    );
  }
}
