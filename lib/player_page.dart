import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'app_theme.dart';
import 'platform_ui.dart';
import 'services/storage_service.dart';
import 'widgets/state_views.dart';

/// Fullscreen player, same behaviour as the reference player:
/// immersiveSticky + content-aware orientation, correct AspectRatio
/// (never stretched), tap = controls, double-tap sides = ±10s with
/// flash, long-press = 2x boost, vertical drag = volume (right) /
/// brightness dim (left), horizontal drag = scrub, swipe down = exit,
/// fit contain/cover toggle, speed + lock controls, auto-hide.
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.controller, this.title = ''});
  final VideoPlayerController controller;
  final String title;
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  static const int _seekStepSeconds = 10;
  bool _controls = true;
  bool _locked = false;
  bool _cover = StorageService.instance.fitCover;
  double _dim = 0; // brightness overlay 0..0.8
  String? _flash; // seek / volume / brightness badge
  Timer? _hideTimer, _flashTimer;
  double _speedBeforeBoost = 1;

  VideoPlayerController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    final ar = _c.value.aspectRatio;
    applyPlayerOrientation(portrait: ar > 0 && ar < 1);
    _c.addListener(_tick);
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _flashTimer?.cancel();
    _c.removeListener(_tick);
    applyBrowseOrientation();
    super.dispose();
  }

  void _tick() { if (mounted) setState(() {}); }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _c.value.isPlaying) setState(() => _controls = false);
    });
  }

  void _showFlash(String text) {
    setState(() => _flash = text);
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  Future<void> _skip(int seconds) async {
    final pos = _c.value.position + Duration(seconds: seconds);
    final dur = _c.value.duration;
    await _c.seekTo(pos < Duration.zero ? Duration.zero : (pos > dur ? dur : pos));
    _showFlash(seconds > 0 ? '+${seconds}s' : '${seconds}s');
    if (StorageService.instance.haptics) HapticFeedback.selectionClick();
  }

  void _onTapUp(TapUpDetails d, double width) {
    if (_locked) { setState(() => _controls = !_controls); return; }
    setState(() => _controls = !_controls);
    if (_controls) _scheduleHide();
  }

  void _onDoubleTap(TapDownDetails d, double width) {
    if (_locked) return;
    _skip(d.localPosition.dx < width / 2 ? -_seekStepSeconds : _seekStepSeconds);
  }

  String _fmt(Duration d) {
    final m = d.inMinutes, s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  Widget _videoSurface() {
    final ar = _c.value.aspectRatio > 0 ? _c.value.aspectRatio : 16 / 9;
    if (_cover) {
      // Cover: fill screen, crop overflow, aspect preserved (no stretch).
      return SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(width: _c.value.size.width, height: _c.value.size.height,
              child: VideoPlayer(_c)),
        ),
      );
    }
    // Contain: exact aspect ratio, letterboxed, never stretched.
    return Center(child: AspectRatio(aspectRatio: ar, child: VideoPlayer(_c)));
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          return Stack(fit: StackFit.expand, children: [
            if (v.isInitialized) _videoSurface(),
            if (_dim > 0) IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: _dim))),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _onTapUp(d, width),
                onDoubleTapDown: (d) => _onDoubleTap(d, width),
                onDoubleTap: () {},
                onLongPressStart: (_) {
                  if (_locked) return;
                  _speedBeforeBoost = v.playbackSpeed;
                  _c.setPlaybackSpeed(2.0);
                  _showFlash('2x');
                },
                onLongPressEnd: (_) => _c.setPlaybackSpeed(_speedBeforeBoost),
                onLongPressCancel: () => _c.setPlaybackSpeed(_speedBeforeBoost),
                onVerticalDragUpdate: (d) {
                  if (_locked) return;
                  final right = d.localPosition.dx > width / 2;
                  if (right) {
                    final vol = (v.volume - d.delta.dy / 300).clamp(0.0, 1.0);
                    _c.setVolume(vol);
                    _showFlash('Volume ${(vol * 100).round()}%');
                  } else {
                    setState(() => _dim = (_dim + d.delta.dy / 400).clamp(0.0, 0.8));
                    _showFlash('Brightness ${((1 - _dim) * 100).round()}%');
                  }
                },
                onHorizontalDragUpdate: (d) {
                  if (_locked || v.duration == Duration.zero) return;
                  final delta = Duration(milliseconds: (d.delta.dx / width * v.duration.inMilliseconds).round());
                  _c.seekTo(v.position + delta);
                },
                onVerticalDragEnd: (d) {
                  if (!_locked && (d.primaryVelocity ?? 0) > 900) Navigator.of(context).pop();
                },
              ),
            ),
            if (v.isBuffering) const Center(child: Spinner(size: 40, color: Colors.white)),
            if (_flash != null)
              Center(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(999)),
                child: Text(_flash!, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              )),
            AnimatedOpacity(
              opacity: _controls ? 1 : 0, duration: Motion.fade,
              child: IgnorePointer(ignoring: !_controls, child: _controlsBar(v)),
            ),
          ]);
        }),
      ),
    );
  }

  Widget _controlsBar(VideoPlayerValue v) {
    return Stack(children: [
      Positioned(
        top: 0, left: 0, right: 0,
        child: Container(
          padding: EdgeInsets.fromLTRB(8, MediaQuery.viewPaddingOf(context).top + 4, 8, 24),
          decoration: const BoxDecoration(gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Colors.black54, Colors.transparent])),
          child: Row(children: [
            IconButton(icon: const Icon(CupertinoIcons.chevron_down, color: Colors.white),
                onPressed: () => Navigator.of(context).pop()),
            Expanded(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
            IconButton(
              icon: Icon(_locked ? CupertinoIcons.lock_fill : CupertinoIcons.lock_open, color: Colors.white),
              tooltip: _locked ? 'Unlock' : 'Lock controls',
              onPressed: () => setState(() => _locked = !_locked)),
            if (!_locked) ...[
              IconButton(
                icon: Icon(_cover ? CupertinoIcons.rectangle_compress_vertical : CupertinoIcons.rectangle_expand_vertical, color: Colors.white),
                tooltip: _cover ? 'Fit screen (contain)' : 'Fill screen (cover)',
                onPressed: () {
                  setState(() => _cover = !_cover);
                  StorageService.instance.setFitCover(_cover);
                  _showFlash(_cover ? 'Fill' : 'Fit');
                }),
              PopupMenuButton<double>(
                icon: const Icon(CupertinoIcons.gauge, color: Colors.white),
                initialValue: v.playbackSpeed,
                onSelected: (s) { _c.setPlaybackSpeed(s); StorageService.instance.setSpeed(s); },
                itemBuilder: (_) => [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                    .map((s) => PopupMenuItem(value: s, child: Text('${s}x'))).toList(),
              ),
            ],
          ]),
        ),
      ),
      if (!_locked)
        Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(iconSize: 40, icon: const Icon(CupertinoIcons.gobackward_10, color: Colors.white),
              onPressed: () => _skip(-_seekStepSeconds)),
          const SizedBox(width: 28),
          IconButton(iconSize: 64,
              icon: Icon(v.isPlaying ? CupertinoIcons.pause_circle_fill : CupertinoIcons.play_circle_fill, color: Colors.white),
              onPressed: () { v.isPlaying ? _c.pause() : _c.play(); _scheduleHide(); }),
          const SizedBox(width: 28),
          IconButton(iconSize: 40, icon: const Icon(CupertinoIcons.goforward_10, color: Colors.white),
              onPressed: () => _skip(_seekStepSeconds)),
        ])),
      Positioned(
        left: 16, right: 16, bottom: MediaQuery.viewPaddingOf(context).bottom + 10,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          VideoProgressIndicator(_c, allowScrubbing: !_locked,
              colors: const VideoProgressColors(playedColor: AppColors.accent, bufferedColor: Colors.white38, backgroundColor: Colors.white24)),
          const SizedBox(height: 6),
          Row(children: [
            Text('${_fmt(v.position)} / ${_fmt(v.duration)}',
                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
            const Spacer(),
            Icon(v.volume == 0 ? CupertinoIcons.volume_off : CupertinoIcons.volume_up, color: Colors.white70, size: 18),
          ]),
        ]),
      ),
    ]);
  }
}
