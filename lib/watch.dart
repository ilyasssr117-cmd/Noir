import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'download.dart';
import 'buttons.dart';
import 'models.dart';
import 'net.dart';
import 'player.dart';
import 'store.dart';
import 'streams.dart';
import 'theme.dart';
import 'topbar.dart';
import 'widgets.dart';

/// Watch page. All controls live INSIDE the video. Quality switching
/// stays within the same-video group and preserves position; a stream
/// whose real duration doesn't match the expected one is treated as an
/// ad/preview and skipped automatically.
class WatchPage extends StatefulWidget {
  const WatchPage({super.key, required this.video, this.related = const []});
  final VideoItem video;
  final List<VideoItem> related;

  /// Which candidate playback starts on for a quality preference.
  /// Candidates arrive best-group-first, quality descending within the
  /// group. high = highest, low = lowest of the group, auto = highest
  /// at or under 720p (fast start), else the group's lowest.
  static int startIndexFor(List<StreamCandidate> candidates, String quality) {
    if (candidates.isEmpty) return 0;
    final group = candidates.first.group;
    final same = candidates.where((c) => c.group == group).toList();
    switch (quality) {
      case 'high':
        return 0;
      case 'low':
        return candidates.indexOf(same.last);
      default: // auto
        for (final c in same) {
          final n = int.tryParse(c.label.replaceAll(RegExp(r'[^0-9]'), ''));
          if (n != null && n <= 720) return candidates.indexOf(c);
        }
        return candidates.indexOf(same.last);
    }
  }

  @override
  State<WatchPage> createState() => _WatchPageState();
}

class _WatchPageState extends State<WatchPage> {
  VideoPlayerController? _player;
  WebViewController? _web;
  List<StreamCandidate> _candidates = [];
  String? _embed;
  int _idx = 0;
  bool _loading = true, _useEmbed = false, _failed = false, _busy = false;
  bool _controls = true;
  Timer? _hide;
  int _lastProgressSave = 0;
  bool _advanced = false;

  @override
  void initState() {
    super.initState();
    // Deferred: addHistory notifies listeners, and notifying during the
    // route's first build throws "setState during build" in listeners
    // underneath (Home/Library) and can break the push.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Store.instance.addHistory(widget.video);
    });
    _resolve();
  }

  Future<void> _resolve() async {
    // A downloaded copy plays from disk — that is what Download is for.
    final local = await Downloads.instance.localFile(widget.video);
    if (!mounted) return;
    if (local != null) {
      _candidates = [
        StreamCandidate(local.uri.toString(), 'local', 'Downloaded', 0),
      ];
      _play(0);
      return;
    }
    final res = await Streams.resolve(
      widget.video.url,
      expectedSeconds: widget.video.seconds,
    );
    if (!mounted) return;
    _candidates = res.candidates;
    _embed = res.embed;
    if (_candidates.isEmpty) {
      if (_embed != null) {
        _playEmbed();
      } else {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
      return;
    }
    _play(WatchPage.startIndexFor(_candidates, Store.instance.quality));
  }

  bool _durationOk(Duration actual) {
    final expected = widget.video.seconds;
    if (expected <= 0 || actual == Duration.zero) return true;
    final a = actual.inSeconds;
    if (expected >= 180 && a < 90) return false; // ad / preview
    return a >= expected * 0.5 && a <= expected * 1.6 + 60;
  }

  Future<void> _play(
    int i, {
    Duration? resumeAt,
    bool wasPlaying = true,
  }) async {
    if (_busy || i < 0 || i >= _candidates.length) return;
    _busy = true;
    final old = _player;
    final uri = Uri.parse(_candidates[i].url);
    final c = uri.scheme == 'file'
        ? VideoPlayerController.file(File.fromUri(uri))
        : VideoPlayerController.networkUrl(
            uri,
            httpHeaders: headers(widget.video.url),
          ); // Referer always
    try {
      await c.initialize().timeout(const Duration(seconds: 20));
    } catch (_) {
      await c.dispose();
      _busy = false;
      _fallback(i);
      return;
    }
    if (!mounted) {
      await c.dispose();
      return;
    }
    if (!_durationOk(c.value.duration)) {
      // Wrong video / ad: never show it, try the next candidate.
      await c.dispose();
      _busy = false;
      _fallback(i);
      return;
    }
    _idx = i;
    _player = c;
    c.addListener(_tick);
    await c.setPlaybackSpeed(Store.instance.speed);
    final resume = resumeAt ??
        Duration(
          seconds: (Store.instance.progressOf(widget.video) *
                  c.value.duration.inSeconds)
              .round(),
        );
    if (resume > const Duration(seconds: 5) &&
        resume < c.value.duration - const Duration(seconds: 10)) {
      await c.seekTo(resume);
    }
    setState(() {
      _loading = false;
      _useEmbed = false;
      _failed = false;
    });
    if (wasPlaying && Store.instance.autoplay) c.play();
    _busy = false;
    await old?.dispose();
    _scheduleHide();
  }

  void _fallback(int from) {
    if (from + 1 < _candidates.length) {
      _play(from + 1);
    } else if (_embed != null && !_useEmbed) {
      _playEmbed();
    } else if (mounted) {
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _tick() {
    final c = _player;
    if (c == null || !mounted) return;
    if (c.value.hasError && !_busy) {
      _fallback(_idx);
      return;
    }
    final v = c.value;
    if (v.isInitialized && v.duration > Duration.zero) {
      final sec = v.position.inSeconds;
      if ((sec - _lastProgressSave).abs() >= 5) {
        _lastProgressSave = sec;
        Store.instance.setProgress(
          widget.video,
          v.position.inMilliseconds / v.duration.inMilliseconds,
        );
      }
      if (v.position >= v.duration - const Duration(milliseconds: 400) &&
          !v.isPlaying) {
        Store.instance.setProgress(widget.video, 1);
        if (Store.instance.autoplayNext && !_advanced) {
          _advanced = true;
          final rest =
              widget.related.where((e) => e.key != widget.video.key).toList();
          if (rest.isNotEmpty) {
            Navigator.of(context).pushReplacement(
              pageRoute(
                context,
                (_) => WatchPage(video: rest.first, related: widget.related),
              ),
            );
            return;
          }
        }
      }
    }
    // No setState here: the player updates several times a second and
    // rebuilding the whole page (incl. the Up Next list) made scrolling
    // stutter. Only the controls listen to the controller (see _surface).
  }

  /// Quality menu: same group only, position preserved.
  Future<void> _switchQuality(int i) async {
    final c = _player;
    if (c == null || i == _idx) return;
    if (_candidates[i].group != _candidates[_idx].group)
      return; // never another video
    await _play(i, resumeAt: c.value.position, wasPlaying: c.value.isPlaying);
  }

  void _playEmbed() {
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(_embed!), headers: headers(widget.video.url));
    if (mounted)
      setState(() {
        _loading = false;
        _useEmbed = true;
      });
  }

  Future<void> _fullscreen() async {
    final c = _player;
    if (c == null || !c.value.isInitialized) return;
    await Navigator.of(context).push(
      CupertinoPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlayerPage(controller: c, title: widget.video.title),
      ),
    );
    if (mounted) setState(() {});
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && (_player?.value.isPlaying ?? false)) {
        setState(() => _controls = false);
      }
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    _player?.removeListener(_tick);
    _player?.dispose();
    super.dispose();
  }

  List<StreamCandidate> get _qualities {
    if (_candidates.isEmpty) return const [];
    final group = _candidates[_idx].group;
    return _candidates.where((c) => c.group == group).toList();
  }

  Widget _surface() {
    if (_loading) {
      return Stack(
        fit: StackFit.expand,
        children: [
          VideoThumb(video: widget.video, memWidth: 720),
          const ColoredBox(color: Colors.black45),
          const Loading(),
        ],
      );
    }
    if (_failed) {
      return Empty(
        inDock: false,
        icon: CupertinoIcons.exclamationmark_triangle,
        title: 'Could not play',
        action: 'Retry',
        onAction: () {
          Streams.invalidate(widget.video.url);
          setState(() {
            _loading = true;
            _failed = false;
          });
          _resolve();
        },
      );
    }
    if (_useEmbed && _web != null) return WebViewWidget(controller: _web!);
    final c = _player;
    if (c == null || !c.value.isInitialized) return const SizedBox.shrink();
    final v = c.value;
    final ar = v.aspectRatio > 0 ? v.aspectRatio : 16 / 9;
    return Stack(
      alignment: Alignment.center,
      children: [
        Center(
          child: AspectRatio(aspectRatio: ar, child: VideoPlayer(c)),
        ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() => _controls = !_controls);
              if (_controls) _scheduleHide();
            },
            onDoubleTap: _fullscreen,
          ),
        ),
        Positioned.fill(
          child: ListenableBuilder(
            listenable: c,
            builder: (_, __) => Stack(
              fit: StackFit.expand,
              children: [
                if (c.value.isBuffering) const Loading(),
                AnimatedOpacity(
                  opacity: _controls ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child:
                      IgnorePointer(ignoring: !_controls, child: _overlay(c)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _seekBy(int sec) async {
    final c = _player;
    if (c == null) return;
    final pos = c.value.position + Duration(seconds: sec);
    final dur = c.value.duration;
    await c.seekTo(
      pos < Duration.zero ? Duration.zero : (pos > dur ? dur : pos),
    );
    if (Store.instance.haptics) HapticFeedback.selectionClick();
    _scheduleHide();
  }

  Future<void> _pickQuality() async {
    final picked = await showPicker<int>(
      context,
      title: 'Quality',
      selected: _idx,
      options: [for (final q in _qualities) (_candidates.indexOf(q), q.label)],
    );
    if (picked != null) _switchQuality(picked);
  }

  Widget _overlay(VideoPlayerController c) {
    final v = c.value;
    const timeStyle = TextStyle(
      color: Colors.white70,
      fontSize: 11,
      fontWeight: FontWeight.w500,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    final left = v.duration - v.position;
    return Stack(
      children: [
        // Flat dim, like the system player.
        const Positioned.fill(child: ColoredBox(color: Color(0x66000000))),
        Positioned(
          top: 2,
          right: 2,
          child: Row(
            children: [
              if (_qualities.length > 1)
                RoundIconButton(
                  icon: CupertinoIcons.slider_horizontal_3,
                  size: 34,
                  iconSize: 17,
                  onTap: _pickQuality,
                  label: 'Quality',
                ),
              RoundIconButton(
                icon: CupertinoIcons.fullscreen,
                size: 34,
                iconSize: 17,
                onTap: _fullscreen,
                label: 'Fullscreen',
              ),
            ],
          ),
        ),
        // The buffering spinner owns the center while loading.
        if (!v.isBuffering)
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Glyph(
                  CupertinoIcons.gobackward_10,
                  size: 28,
                  onTap: () => _seekBy(-10),
                  label: 'Back 10 seconds',
                ),
                const SizedBox(width: 18),
                Glyph(
                  v.isPlaying
                      ? CupertinoIcons.pause_fill
                      : CupertinoIcons.play_fill,
                  size: 40,
                  onTap: () {
                    v.isPlaying ? c.pause() : c.play();
                    _scheduleHide();
                  },
                  label: v.isPlaying ? 'Pause' : 'Play',
                ),
                const SizedBox(width: 18),
                Glyph(
                  CupertinoIcons.goforward_10,
                  size: 28,
                  onTap: () => _seekBy(10),
                  label: 'Forward 10 seconds',
                ),
              ],
            ),
          ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 4,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              VideoProgressIndicator(
                c,
                allowScrubbing: true,
                padding: const EdgeInsets.symmetric(vertical: 8),
                colors: const VideoProgressColors(
                  playedColor: N.red,
                  bufferedColor: Colors.white38,
                  backgroundColor: Colors.white24,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(fmtTime(v.position), style: timeStyle),
                  Text(
                    '-${fmtTime(left.isNegative ? Duration.zero : left)}',
                    style: timeStyle,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Action row button: glass-gray NoirButton, optional red glyph.
  Widget _action(IconData icon, String label, VoidCallback onTap,
      {Color? tint}) {
    return NoirButton(
      label: label,
      icon: icon,
      iconColor: tint,
      style: NoirButtonStyle.secondary,
      expand: true,
      onPressed: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final m = context.margin;
    final related = widget.related
        .where((v) => v.key != widget.video.key && v.thumb.trim().isNotEmpty)
        .toList();
    return Scaffold(
      backgroundColor: N.bg,
      appBar: NoirTopBar(
        title: Text(
          'NOIR',
          style: TextStyle(
            fontSize: 15,
            letterSpacing: 3,
            fontWeight: FontWeight.w800,
            color: N.text,
          ),
        ),
      ),
      body: ListView(
        physics: scrollPhysics,
        padding: EdgeInsets.only(bottom: 32 + context.safe.bottom),
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(color: Colors.black, child: _surface()),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(m, 16, m, 4),
            child: Text(
              widget.video.title,
              style: N.head.copyWith(fontSize: 20),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: m),
            child: Text(widget.video.duration, style: N.caption),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(m, 16, m, 0),
            child: ListenableBuilder(
              listenable: store,
              builder: (_, __) {
                final fav = store.isFav(widget.video);
                return Row(
                  children: [
                    Expanded(
                      child: _action(
                        fav ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                        fav ? 'Favorited' : 'Favorite',
                        () {
                          if (store.haptics) HapticFeedback.lightImpact();
                          store.toggleFav(widget.video);
                        },
                        tint: fav ? N.red : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _action(
                        store.downloads.any((v) => v.key == widget.video.key)
                            ? CupertinoIcons.checkmark_circle_fill
                            : CupertinoIcons.arrow_down_circle,
                        store.downloads.any((v) => v.key == widget.video.key)
                            ? 'Downloaded'
                            : 'Download',
                        () {
                          if (store.downloads
                              .any((v) => v.key == widget.video.key)) {
                            toast(context, 'Already in Library.');
                            return;
                          }
                          Downloads.instance.download(widget.video);
                          toast(context, 'Downloading. Find it in Library.');
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (related.isNotEmpty) ...[
            const SectionTitle('Up Next', top: 28, bottom: 14),
            for (final v in related.take(30))
              Padding(
                padding: EdgeInsets.fromLTRB(m, 0, m, 16),
                child: VideoRow(video: v, related: related),
              ),
          ],
        ],
      ),
    );
  }
}
