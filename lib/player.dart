import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'buttons.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> browseOrientation() async {
  try {
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  } catch (_) {}
}

Future<void> playerOrientation({bool portrait = false}) async {
  try {
    await SystemChrome.setPreferredOrientations(
      portrait
          ? const [DeviceOrientation.portraitUp]
          : const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ],
    );
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  } catch (_) {}
}

String fmtTime(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
  return '${h > 0 ? '$h:' : ''}$mm:${s.toString().padLeft(2, '0')}';
}

/// Fullscreen player. Correct aspect always; controls inside the video.
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.controller, this.title = ''});
  final VideoPlayerController controller;
  final String title;
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  bool _controls = true;
  bool _cover = false;
  String? _flash;
  Timer? _hide, _flashTimer;
  double _speedBefore = 1;
  bool _boosting = false;

  VideoPlayerController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    final ar = c.value.aspectRatio;
    playerOrientation(portrait: ar > 0 && ar < 1);
    c.addListener(_tick);
    _scheduleHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _flashTimer?.cancel();
    if (_boosting) c.setPlaybackSpeed(_speedBefore);
    c.removeListener(_tick);
    browseOrientation();
    super.dispose();
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && c.value.isPlaying) setState(() => _controls = false);
    });
  }

  void _showFlash(String t) {
    setState(() => _flash = t);
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  Future<void> _skip(int sec) async {
    final pos = c.value.position + Duration(seconds: sec);
    final dur = c.value.duration;
    await c.seekTo(
      pos < Duration.zero ? Duration.zero : (pos > dur ? dur : pos),
    );
    _showFlash(sec > 0 ? '+${sec}s' : '${sec}s');
    if (Store.instance.haptics) HapticFeedback.selectionClick();
  }

  Widget _surface() {
    final ar = c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9;
    if (_cover) {
      return SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: c.value.size.width,
            height: c.value.size.height,
            child: VideoPlayer(c),
          ),
        ),
      );
    }
    return Center(
      child: AspectRatio(aspectRatio: ar, child: VideoPlayer(c)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = c.value;
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (v.isInitialized) _surface(),
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => _controls = !_controls);
                    if (_controls) _scheduleHide();
                  },
                  onDoubleTapDown: (d) =>
                      _skip(d.localPosition.dx < width / 2 ? -10 : 10),
                  onDoubleTap: () {},
                  onLongPressStart: (_) {
                    _speedBefore = v.playbackSpeed;
                    _boosting = true;
                    c.setPlaybackSpeed(2);
                    _showFlash('2x');
                  },
                  onLongPressEnd: (_) {
                    _boosting = false;
                    c.setPlaybackSpeed(_speedBefore);
                  },
                  onLongPressCancel: () {
                    _boosting = false;
                    c.setPlaybackSpeed(_speedBefore);
                  },
                  onVerticalDragEnd: (d) {
                    if ((d.primaryVelocity ?? 0) > 900)
                      Navigator.of(context).pop();
                  },
                ),
              ),
              if (v.isBuffering)
                const Center(
                  child: CupertinoActivityIndicator(
                    radius: 16,
                    color: Colors.white,
                  ),
                ),
              if (_flash != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _flash!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              AnimatedOpacity(
                opacity: _controls ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(ignoring: !_controls, child: _bar(v)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _bar(VideoPlayerValue v) {
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              8 + context.safe.left,
              context.safe.top + 4,
              8 + context.safe.right,
              20,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black54, Colors.transparent],
              ),
            ),
            child: Row(
              children: [
                RoundIconButton(
                  icon: CupertinoIcons.chevron_down,
                  size: 36,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).pop(),
                  label: 'Close',
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                RoundIconButton(
                  icon: _cover
                      ? CupertinoIcons.rectangle_compress_vertical
                      : CupertinoIcons.rectangle_expand_vertical,
                  size: 36,
                  iconSize: 18,
                  label: 'Fit or fill',
                  onTap: () {
                    setState(() => _cover = !_cover);
                    _showFlash(_cover ? 'Fill' : 'Fit');
                  },
                ),
                RoundIconButton(
                  icon: CupertinoIcons.gauge,
                  size: 36,
                  iconSize: 18,
                  label: 'Speed',
                  onTap: () async {
                    final s = await showPicker<double>(
                      context,
                      title: 'Playback speed',
                      selected: v.playbackSpeed,
                      options: [
                        for (final x in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                          (x, '${x}x'),
                      ],
                    );
                    if (s != null) {
                      c.setPlaybackSpeed(s);
                      Store.instance.setSpeed(s);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Glyph(
                CupertinoIcons.gobackward_10,
                size: 34,
                onTap: () => _skip(-10),
                label: 'Back 10 seconds',
              ),
              const SizedBox(width: 30),
              Glyph(
                v.isPlaying
                    ? CupertinoIcons.pause_fill
                    : CupertinoIcons.play_fill,
                size: 52,
                label: v.isPlaying ? 'Pause' : 'Play',
                onTap: () {
                  v.isPlaying ? c.pause() : c.play();
                  _scheduleHide();
                },
              ),
              const SizedBox(width: 30),
              Glyph(
                CupertinoIcons.goforward_10,
                size: 34,
                onTap: () => _skip(10),
                label: 'Forward 10 seconds',
              ),
            ],
          ),
        ),
        Positioned(
          left: 16 + context.safe.left,
          right: 16 + context.safe.right,
          bottom: context.safe.bottom + 10,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              VideoProgressIndicator(
                c,
                allowScrubbing: true,
                padding: const EdgeInsets.symmetric(vertical: 10),
                colors: const VideoProgressColors(
                  playedColor: N.red,
                  bufferedColor: Colors.white38,
                  backgroundColor: Colors.white24,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      fmtTime(v.position),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    '-${fmtTime(v.duration - v.position < Duration.zero ? Duration.zero : v.duration - v.position)}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
