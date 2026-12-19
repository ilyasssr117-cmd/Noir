import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/video_item.dart';
import '../services/http_client.dart';
import '../services/storage_service.dart';
import '../services/stream_extractor.dart';
import '../widgets/video_card.dart';

class WatchScreen extends StatefulWidget {
  final VideoItem video;
  final List<VideoItem> related;
  const WatchScreen({super.key, required this.video, this.related = const []});
  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  VideoPlayerController? _player;
  WebViewController? _web;
  List<String> _streams = [];
  String? _embed;
  int _idx = 0;
  bool _loading = true;
  bool _useEmbed = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    StorageService.instance.addHistory(widget.video);
    _resolve();
  }

  Future<void> _resolve() async {
    final res = await StreamExtractor().resolve(widget.video.url);
    if (!mounted) return;
    _streams = res.streams;
    _embed = res.embedUrl;
    // quality preference
    final q = StorageService.instance.quality;
    if (q == 'low') _streams = _streams.reversed.toList();
    if (_streams.isNotEmpty) {
      _play(0);
    } else if (_embed != null) {
      _playEmbed(); // embed = last resort
    } else {
      setState(() { _loading = false; _failed = true; });
    }
  }

  Future<void> _play(int i) async {
    _idx = i;
    await _player?.dispose();
    final url = _streams[i];
    final c = VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: noirHeaders(widget.video.url), // always Referer
    );
    _player = c;
    c.addListener(() {
      if (!mounted) return;
      if (c.value.hasError) _next();
      setState(() {});
    });
    try {
      await c.initialize();
      if (!mounted) return;
      setState(() { _loading = false; _useEmbed = false; });
      if (StorageService.instance.autoplay) c.play();
    } catch (_) {
      _next();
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

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    final related = widget.related.where((v) => v.key != widget.video.key).toList();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('NOIR', style: TextStyle(letterSpacing: 3, fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              color: Colors.black,
              child: _loading
                  ? const Center(child: CupertinoActivityIndicator(color: Colors.white, radius: 16))
                  : _failed
                      ? Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            const Text('Could not play this video', style: TextStyle(color: Colors.white54)),
                            const SizedBox(height: 10),
                            CupertinoButton.filled(
                              onPressed: () { setState(() { _loading = true; _failed = false; }); _resolve(); },
                              child: const Text('Retry'),
                            ),
                          ]),
                        )
                      : _useEmbed && _web != null
                          ? WebViewWidget(controller: _web!)
                          : _player != null && _player!.value.isInitialized
                              ? Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    VideoPlayer(_player!),
                                    GestureDetector(
                                      onTap: () => setState(() {
                                        _player!.value.isPlaying ? _player!.pause() : _player!.play();
                                      }),
                                      child: Container(
                                        color: Colors.transparent,
                                        child: Icon(
                                          _player!.value.isPlaying
                                              ? CupertinoIcons.pause_circle_fill
                                              : CupertinoIcons.play_circle_fill,
                                          color: Colors.white.withValues(alpha: _player!.value.isPlaying ? 0.0 : 0.9),
                                          size: 64,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: 0, right: 0, bottom: 0,
                                      child: VideoProgressIndicator(_player!, allowScrubbing: true,
                                          colors: const VideoProgressColors(playedColor: Colors.white)),
                                    ),
                                  ],
                                )
                              : const SizedBox.shrink(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(widget.video.title,
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700, height: 1.3)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(children: [
              ListenableBuilder(
                listenable: store,
                builder: (_, __) => IconButton(
                  icon: Icon(
                    store.isFav(widget.video) ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                    color: store.isFav(widget.video) ? Colors.redAccent : Colors.white,
                  ),
                  onPressed: () => store.toggleFav(widget.video),
                ),
              ),
              if (_streams.isNotEmpty)
                IconButton(
                  icon: const Icon(CupertinoIcons.arrow_down_circle, color: Colors.white),
                  tooltip: 'Download',
                  onPressed: () => launchUrl(Uri.parse(_streams[_idx.clamp(0, _streams.length - 1)]),
                      mode: LaunchMode.externalApplication),
                ),
              if (_streams.length > 1)
                TextButton(
                  onPressed: _next,
                  child: const Text('Next quality', style: TextStyle(color: Colors.white70)),
                ),
            ]),
          ),
          if (related.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text('Up next',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            ...related.take(30).map((v) => Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  child: VideoCard(video: v, related: related),
                )),
          ],
        ],
      ),
    );
  }
}
