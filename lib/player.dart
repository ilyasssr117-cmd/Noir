import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'buttons.dart';
import 'player_controls.dart';
import 'progress.dart' show fmtProgressTime;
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

String fmtTime(Duration d) => fmtProgressTime(d);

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
  bool? _flashForward;
  int _skipTotal = 0;
  final _seekAcc = SeekAccumulator();
  Timer? _hide, _flashTimer;
  double _speedBefore = 1;
  bool _boosting = false;

  VideoPlayerController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    final ar = c.value.aspectRatio;
    playerOrientation(portrait: ar > 0 && ar < 1);
    // No page-level tick listener: VideoControls rebuilds itself on
    // position updates. setState here rebuilt the whole fullscreen
    // page several times a second.
    _scheduleHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _flashTimer?.cancel();
    if (_boosting) c.setPlaybackSpeed(_speedBefore);
    browseOrientation();
    super.dispose();
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && c.value.isPlaying) setState(() => _controls = false);
    });
  }

  void _showFlash(String t, {bool? forward}) {
    setState(() {
      _flash = t;
      _flashForward = forward;
      if (forward == null) _skipTotal = 0;
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      _seekAcc.reset();
      if (mounted) {
        setState(() {
          _flash = null;
          _flashForward = null;
          _skipTotal = 0;
        });
      }
    });
  }

  void _skip(bool forward) {
    doubleTapSeek(c, forward: forward, accumulator: _seekAcc);
    _skipTotal = accumulateSkip(_skipTotal, _flashForward, forward);
    _showFlash('${forward ? '+' : '-'}$_skipTotal' 's', forward: forward);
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
      child: RepaintBoundary(
        child: AspectRatio(aspectRatio: ar, child: VideoPlayer(c)),
      ),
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
                      _skip(d.localPosition.dx >= width / 2),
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
                    if ((d.primaryVelocity ?? 0) > 900) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              ),
              if (_flash != null) SeekFlash(_flash!, forward: _flashForward),
              AnimatedOpacity(
                opacity: _controls ? 1 : 0,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                child: IgnorePointer(ignoring: !_controls, child: _bar()),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _bar() {
    return VideoControls(
      controller: c,
      title: widget.title,
      centerSize: 40,
      hideCenter: _flashForward != null,
      progressLabelSize: 12,
      horizontalInset: 16,
      bottomInset: context.safe.bottom + 10,
      onSeek: (target) {
        _seekAcc.reset();
        if (mounted) {
          setState(() {
            _skipTotal = 0;
            _flash = null;
            _flashForward = null;
          });
        }
        c.seekTo(target);
        _scheduleHide();
      },
      onPlayPause: () {
        c.value.isPlaying ? c.pause() : c.play();
        _scheduleHide();
      },
      topLeading: RoundIconButton(
        icon: CupertinoIcons.chevron_down,
        size: 36,
        iconSize: 18,
        onTap: () => Navigator.of(context).pop(),
        label: 'Close',
      ),
      topActions: [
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
              selected: c.value.playbackSpeed,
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
    );
  }
}
