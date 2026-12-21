import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
// ScrollCacheExtent is not re-exported by cupertino_ui on Flutter 3.47.7 (CI),
// so import it explicitly; locally cupertino_ui re-exports it.
// ignore: unnecessary_import
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'download.dart';
import 'buttons.dart';
import 'models.dart';
import 'net.dart';
import 'player.dart';
import 'player_controls.dart';
import 'save.dart';
import 'store.dart';
import 'streams.dart';
import 'theme.dart';
import 'topbar.dart';
import 'touch.dart';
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
  String? _flash;
  bool? _flashForward;
  int _skipTotal = 0;
  final _seekAcc = SeekAccumulator();
  Timer? _hide, _flashTimer;
  int _lastProgressSave = 0;
  bool _advanced = false;
  bool _retryLow = false;

  // --- Stuck-stream watchdog -------------------------------------------
  // A candidate can initialize fine and then buffer/freeze forever.
  // The watchdog polls once a second: buffering > 12s, or playing with
  // a position that has not advanced for > 8s (paused / seeking /
  // ended excluded), moves to the next untried candidate at the same
  // position, then the embed, then the failed state. Every candidate
  // is tried at most once per resolve, so recovery always terminates.
  Timer? _watchdog;
  DateTime? _bufferingSince;
  DateTime _lastAdvanceAt = DateTime.now();
  DateTime _lastSeekAt = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _lastPos = Duration.zero;
  final Set<int> _tried = {};
  bool _embedTried = false;
  int _recoveryAttempts = 0;

  /// Fullscreen shares this page's controller. Disposing/swapping it
  /// under the pushed route would break that route, so recovery
  /// detected while fullscreen is only marked pending and acted on
  /// (if still stuck) when the route returns.
  bool _fullscreenOpen = false;
  bool _pendingRecovery = false;

  @override
  void initState() {
    super.initState();
    // Deferred: addHistory notifies listeners, and notifying during the
    // route's first build throws "setState during build" in listeners
    // underneath (Home/Library) and can break the push.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Store.instance.addHistory(widget.video);
    });
    _watchdog = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _watchdogTick(),
    );
    _resolve();
  }

  Future<void> _resolve() async {
    // Fresh resolve (first load or Retry): every candidate is fair
    // game again. Retry invalidates the stream cache before calling
    // this, so the candidates themselves are re-extracted too.
    _tried.clear();
    _embedTried = false;
    _pendingRecovery = false;
    _recoveryAttempts = 0;
    _resetWatchdogBaselines();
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
    _play(
      WatchPage.startIndexFor(
        _candidates,
        _retryLow ? 'low' : Store.instance.quality,
      ),
    );
  }

  bool _durationOk(Duration actual) {
    final expected = widget.video.seconds;
    if (expected <= 0 || actual == Duration.zero) return true;
    final a = actual.inSeconds;
    if (expected >= 180 && a < 90) return false; // ad / preview
    return a >= expected * 0.5 && a <= expected * 1.6 + 60;
  }

  /// Loads candidate [i]. [playAfter] null means "follow the autoplay
  /// setting" (first load); recovery and quality switches pass the
  /// actual playing state so a paused video stays paused and a playing
  /// one resumes even with autoplay off.
  Future<void> _play(int i, {Duration? resumeAt, bool? playAfter}) async {
    if (_busy || i < 0 || i >= _candidates.length) return;
    // Exactly one controller per candidate: re-entering _play for the
    // candidate already loaded (rebuild, double tap, listener echo)
    // must not create a controller or re-request the stream.
    if (_player != null && _idx == i && _player!.value.isInitialized) return;
    _busy = true;
    _tried.add(i);
    final old = _player;
    final uri = Uri.parse(_candidates[i].url);
    final isFile = uri.scheme == 'file';
    final c = isFile
        ? VideoPlayerController.file(File.fromUri(uri))
        : VideoPlayerController.networkUrl(
            uri,
            // Per-site Referer when the candidate demands one
            // (thotplay segments, fullporner root, non-www IGW).
            httpHeaders: headers(
              _candidates[i].referer.isEmpty
                  ? widget.video.url
                  : _candidates[i].referer,
              forUrl: _candidates[i].url,
              sessionCookies: true,
            ),
            // Format from probe evidence: extension-less playlists /
            // disguised TS need the HLS hint; a progressive mp4
            // behind a .php endpoint needs VideoFormat.other, or
            // AVPlayer init stalls while the server serves 206s.
            formatHint: _candidates[i].hls
                ? VideoFormat.hls
                : _candidates[i].progressive
                ? VideoFormat.other
                : null,
          );
    try {
      // Generous init window: slow CDNs (zload remote_control.php)
      // serve bytes for >12s before AVPlayer reports initialized;
      // timing out and disposing mid-init is what produced the
      // repeated 'connection shut down' requests and endless
      // spinner cycling candidates. Fallback only on real failure.
      await c.initialize().timeout(Duration(seconds: isFile ? 8 : 30));
    } catch (_) {
      await c.dispose();
      _busy = false;
      if (mounted) _fallback(i, resumeAt: resumeAt, playAfter: playAfter);
      return;
    }
    if (!mounted) {
      _busy = false;
      await c.dispose();
      return;
    }
    if (!_durationOk(c.value.duration)) {
      // Wrong video / ad: never show it, try the next candidate.
      await c.dispose();
      _busy = false;
      _fallback(i, resumeAt: resumeAt, playAfter: playAfter);
      return;
    }
    _idx = i;
    _player = c;
    c.addListener(_tick);
    // Show + play as soon as initialized. Speed/seek used to be
    // awaited first (up to 8s of spinner on a slow CDN even though
    // the stream had already arrived); they now run after playback
    // starts and never block the surface.
    setState(() {
      _loading = false;
      _useEmbed = false;
      _failed = false;
    });
    if (playAfter ?? Store.instance.autoplay) c.play();
    _busy = false;
    unawaited(() async {
      try {
        await c
            .setPlaybackSpeed(Store.instance.speed)
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
      final resume =
          resumeAt ??
          Duration(
            seconds:
                (Store.instance.progressOf(widget.video) *
                        c.value.duration.inSeconds)
                    .round(),
          );
      final seekWanted = resumeAt != null
          ? resume > Duration.zero &&
                resume < c.value.duration - const Duration(seconds: 2)
          : resume > const Duration(seconds: 5) &&
                resume < c.value.duration - const Duration(seconds: 10);
      if (seekWanted && _player == c) {
        try {
          await c.seekTo(resume).timeout(const Duration(seconds: 5));
        } catch (_) {}
      }
    }());
    _pendingRecovery = false;
    _resetWatchdogBaselines(position: c.value.position);
    if (old != null && old != c) {
      old.removeListener(_tick);
      await old.dispose();
    }
    _scheduleHide();
  }

  /// Next candidate never attempted this resolve: forward from [from]
  /// first, then wrap — the start index is often mid-list (auto
  /// quality), and the higher qualities before it deserve a try too.
  int? _nextUntried(int from) {
    for (var i = from + 1; i < _candidates.length; i++) {
      if (!_tried.contains(i)) return i;
    }
    for (var i = 0; i < from && i < _candidates.length; i++) {
      if (!_tried.contains(i)) return i;
    }
    return null;
  }

  void _fallback(int from, {Duration? resumeAt, bool? playAfter}) {
    final next = _nextUntried(from);
    if (next != null) {
      _play(next, resumeAt: resumeAt, playAfter: playAfter);
    } else if (_embed != null && !_embedTried) {
      _playEmbed();
    } else {
      _fail();
    }
  }

  /// Terminal failure: forget the resolved links (they may be expired
  /// or dead) so Retry re-resolves from scratch, and stop the player
  /// instead of leaving it buffering behind the error.
  void _fail() {
    Streams.invalidate(widget.video.url);
    final old = _player;
    _player = null;
    if (old != null) {
      old.removeListener(_tick);
      old.dispose();
    }
    if (mounted) {
      setState(() {
        _loading = false;
        _useEmbed = false;
        _failed = true;
      });
    }
  }

  void _resetWatchdogBaselines({Duration position = Duration.zero}) {
    _bufferingSince = null;
    _lastAdvanceAt = DateTime.now();
    _lastPos = position;
  }

  /// A user seek restarts both stuck clocks: buffering right after a
  /// seek is normal, and the position jump must not read as frozen.
  void _noteSeek() {
    _lastSeekAt = DateTime.now();
    _bufferingSince = null;
    _lastAdvanceAt = DateTime.now();
    _lastPos = _player?.value.position ?? _lastPos;
  }

  void _watchdogTick() {
    final c = _player;
    if (!mounted ||
        _busy ||
        _loading ||
        _failed ||
        _useEmbed ||
        c == null ||
        !c.value.isInitialized) {
      return;
    }
    final v = c.value;
    final now = DateTime.now();
    final ended =
        v.duration > Duration.zero &&
        v.position >= v.duration - const Duration(milliseconds: 400);
    if (!v.isPlaying || ended) {
      _resetWatchdogBaselines(position: v.position);
      return;
    }
    if (v.hasError) {
      _recover();
      return;
    }
    const advanceStep = Duration(milliseconds: 250);
    if (v.isBuffering) {
      if (v.position > _lastPos + advanceStep) {
        // Advancing despite the buffering flag (some platforms keep
        // it set): not stuck.
        _resetWatchdogBaselines(position: v.position);
        return;
      }
      _bufferingSince ??= now;
      if (now.difference(_bufferingSince!) > const Duration(seconds: 20)) {
        _recover();
      }
      return;
    }
    _bufferingSince = null;
    if (v.position > _lastPos + advanceStep ||
        v.position < _lastPos - const Duration(seconds: 1)) {
      // Advanced, or jumped (seek from fullscreen / ±10s): healthy.
      _lastPos = v.position;
      _lastAdvanceAt = now;
      return;
    }
    if (now.difference(_lastAdvanceAt) > const Duration(seconds: 8) &&
        now.difference(_lastSeekAt) > const Duration(seconds: 4)) {
      _recover();
    }
  }

  /// The current candidate is stuck or errored: move on at the same
  /// position. Bounded by the tried-set — candidates, then embed,
  /// then [_fail]; never a loop.
  void _recover() {
    if (!mounted || _busy || _failed || _useEmbed) return;
    if (_fullscreenOpen) {
      _pendingRecovery = true;
      return;
    }
    final c = _player;
    final position = c?.value.position ?? Duration.zero;
    final wasPlaying = c?.value.isPlaying ?? false;
    _pendingRecovery = false;
    // Belt and braces on top of the tried-set: recovery can never
    // outnumber the candidates plus the embed.
    if (++_recoveryAttempts > _candidates.length + 1) {
      _fail();
      return;
    }
    // Stop the stuck stream competing for bandwidth; its last frame
    // stays on screen until the next candidate is ready.
    c?.pause();
    if (mounted) setState(() => _controls = true);
    _fallback(
      _idx,
      resumeAt: position > Duration.zero ? position : null,
      playAfter: wasPlaying,
    );
  }

  void _tick() {
    final c = _player;
    if (c == null || !mounted) return;
    if (c.value.hasError && !_busy) {
      // Mid-playback error: same recovery path as a frozen stream.
      // Deferred to a microtask — listeners can fire during build,
      // and recovery calls setState.
      scheduleMicrotask(_recover);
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
          final rest = widget.related
              .where((e) => e.key != widget.video.key)
              .toList();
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
    if (_candidates[i].group != _candidates[_idx].group) {
      return; // never another video
    }
    // A manual quality choice is always allowed, even if that
    // candidate already failed once this resolve.
    _tried.remove(i);
    await _play(i, resumeAt: c.value.position, playAfter: c.value.isPlaying);
  }

  void _playEmbed() {
    _embedTried = true;
    // Stop the native player: leaving it alive under the embed kept
    // its audio/buffering going.
    final old = _player;
    _player = null;
    if (old != null) {
      old.removeListener(_tick);
      old.dispose();
    }
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(_embed!), headers: headers(widget.video.url));
    if (mounted) {
      setState(() {
        _loading = false;
        _failed = false;
        _useEmbed = true;
      });
    }
  }

  Future<void> _fullscreen() async {
    final c = _player;
    // While a candidate is loading/recovering, _player is about to be
    // swapped and disposed — never hand it to the fullscreen route.
    if (_busy || c == null || !c.value.isInitialized) return;
    _fullscreenOpen = true;
    await Navigator.of(context).push(
      CupertinoPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlayerPage(controller: c, title: widget.video.title),
      ),
    );
    _fullscreenOpen = false;
    if (!mounted) return;
    if (_pendingRecovery) {
      _pendingRecovery = false;
      final v = _player?.value;
      final stillStuck =
          v != null &&
          (v.hasError ||
              v.isBuffering ||
              (v.isPlaying &&
                  v.position <= _lastPos + const Duration(milliseconds: 250)));
      if (stillStuck) {
        _recover();
      } else {
        // Recovered on its own in fullscreen; fresh clocks.
        _resetWatchdogBaselines(position: v?.position ?? Duration.zero);
      }
    }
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
    _flashTimer?.cancel();
    _watchdog?.cancel();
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
          // Fresh extraction + lowest quality: repeating the exact
          // candidate/quality that just timed out only repeats the
          // failure; a smaller file initializes far faster.
          _retryLow = true;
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
          child: RepaintBoundary(
            child: AspectRatio(aspectRatio: ar, child: VideoPlayer(c)),
          ),
        ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() => _controls = !_controls);
              if (_controls) _scheduleHide();
            },
            // One seek mechanism: scrub, or double-tap a half for
            // ∓10s. Fullscreen has its own button.
            onDoubleTapDown: (d) {
              final width = MediaQuery.sizeOf(context).width;
              final forward = d.localPosition.dx >= width / 2;
              _noteSeek();
              doubleTapSeek(c, forward: forward, accumulator: _seekAcc);
              // Indicator on the tapped half, accumulating; controls
              // are NOT forced visible by a skip.
              setState(() {
                _skipTotal = accumulateSkip(_skipTotal, _flashForward, forward);
                _flashForward = forward;
                _flash =
                    '${forward ? '+' : '-'}$_skipTotal'
                    's';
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
            },
            onDoubleTap: () {},
          ),
        ),
        if (_flash != null)
          Positioned.fill(child: SeekFlash(_flash!, forward: _flashForward)),
        Positioned.fill(
          child: AnimatedOpacity(
            opacity: _controls ? 1 : 0,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            child: IgnorePointer(ignoring: !_controls, child: _overlay(c)),
          ),
        ),
      ],
    );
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
    return VideoControls(
      controller: c,
      hideCenter: _flashForward != null,
      onSeek: (target) {
        _seekAcc.reset();
        _noteSeek();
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
      topActions: [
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
    );
  }

  /// One compact action chip: icon over short label, single row.
  /// Label scales down instead of truncating (Downloaded always fits).
  Widget _action(
    IconData icon,
    String label,
    VoidCallback onTap, {
    Color? tint,
  }) {
    return Pressable(
      semanticLabel: label,
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: N.fill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: N.line, width: 0.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: tint ?? N.text),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: N.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Non-interactive state chip. Unavailable/stream-only states are not
  /// rendered as buttons, so users cannot tap a decorative dead action.
  Widget _downloadStatus(IconData icon, String label) {
    return Semantics(
      label: label,
      enabled: false,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: N.fill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: N.line, width: 0.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: N.sub),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: N.sub,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _downloadAction(DownloadTask? task, bool downloaded) {
    final dl = Downloads.instance;
    if (downloaded && (task == null || task.done)) {
      return _action(
        CupertinoIcons.checkmark_circle_fill,
        'Downloaded',
        () => toast(context, 'Already in Library.'),
        tint: N.red,
      );
    }
    if (task == null) {
      if (_loading) {
        return _downloadStatus(CupertinoIcons.hourglass, 'Checking');
      }
      final downloadable = _candidates.any(
        (c) =>
            !c.hls && (c.progressive || c.url.toLowerCase().contains('.mp4')),
      );
      if (!downloadable) {
        if (_candidates.isNotEmpty || _embed != null) {
          return _downloadStatus(CupertinoIcons.lock_circle, 'Stream only');
        }
        // An empty extraction result is not a downloadable target. Do not
        // expose a Download action that is known to have no candidate.
        return _downloadStatus(CupertinoIcons.exclamationmark_circle, 'Unavailable');
      }
      return _action(CupertinoIcons.arrow_down_circle, 'Download', () {
        dl.download(widget.video);
        toast(context, 'Downloading. Find it in Library.');
      });
    }
    return switch (task.state) {
      DownloadState.downloading => _action(
        CupertinoIcons.pause_circle,
        'Pause',
        () => dl.pause(task),
      ),
      DownloadState.paused => _action(
        CupertinoIcons.play_circle,
        'Resume',
        () => dl.resume(task),
      ),
      DownloadState.failed =>
        (task.error ?? '').contains('streaming-only')
            ? _downloadStatus(CupertinoIcons.lock_circle, 'Stream only')
            : (task.error ?? '').contains('No downloadable stream found')
                ? _downloadStatus(
                    CupertinoIcons.exclamationmark_circle,
                    'Unavailable',
                  )
                : _action(
                    CupertinoIcons.arrow_clockwise,
                    'Retry',
                    () => dl.resume(task),
                  ),
      _ => _action(
        CupertinoIcons.arrow_down_circle,
        'Download',
        () => dl.download(widget.video),
      ),
    };
  }

  /// Live download state on the video page: %, MB, speed, bar, and
  /// pause/resume + cancel/delete without leaving the page.
  Widget _downloadProgress(DownloadTask task) {
    final dl = Downloads.instance;
    final size = task.totalBytes > 0
        ? '${DownloadEngine.formatBytes(task.receivedBytes)} of '
              '${DownloadEngine.formatBytes(task.totalBytes)}'
        : DownloadEngine.formatBytes(task.receivedBytes);
    final label = switch (task.state) {
      DownloadState.downloading =>
        'Downloading ${task.percent}% · $size'
            '${task.speedLabel.isEmpty ? '' : ' · ${task.speedLabel}'}',
      DownloadState.paused => 'Paused · ${task.percent}% · $size',
      DownloadState.failed =>
        'Failed${task.error == null ? '' : ' · ${task.error}'} · $size kept',
      _ => size,
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: N.fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: N.line, width: 0.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: N.caption.copyWith(
                    color: N.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: task.totalBytes > 0 ? task.progress : null,
                    minHeight: 4,
                    color: task.state == DownloadState.downloading
                        ? N.red
                        : N.faint,
                    backgroundColor: N.surface2,
                  ),
                ),
              ],
            ),
          ),
          if (task.stopping)
            const SizedBox(
              width: 44,
              height: 44,
              child: Center(child: CupertinoActivityIndicator(radius: 9)),
            )
          else ...[
            Glyph(
              CupertinoIcons.trash,
              size: 19,
              color: N.red,
              label: 'Delete download',
              onTap: () => dl.cancel(task),
            ),
          ],
        ],
      ),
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
      appBar: const NoirTopBar(title: Wordmark(mark: 24)),
      body: ListView(
        // Primary scroll view: iOS status-bar tap returns to top.
        primary: true,
        physics: scrollPhysics,
        padding: EdgeInsets.only(bottom: 32 + context.safe.bottom),
        scrollCacheExtent: const ScrollCacheExtent.pixels(700),
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(color: Colors.black, child: _surface()),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(m, 14, m, 2),
            child: Text(
              widget.video.title,
              style: N.head.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(m, 12, m, 0),
            child: ListenableBuilder(
              listenable: Listenable.merge([store, Downloads.instance]),
              builder: (_, __) {
                final fav = store.isFav(widget.video);
                final dl = Downloads.instance;
                final task = dl.taskFor(widget.video);
                final downloaded = store.downloads.any(
                  (v) => v.key == widget.video.key,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _action(
                            fav
                                ? CupertinoIcons.heart_fill
                                : CupertinoIcons.heart,
                            fav ? 'Favorited' : 'Favorite',
                            () {
                              if (store.haptics) {
                                HapticFeedback.lightImpact();
                              }
                              store.toggleFav(widget.video);
                            },
                            tint: fav ? N.red : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: _downloadAction(task, downloaded)),
                        if (downloaded && (task == null || task.done)) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _action(
                              CupertinoIcons.photo_on_rectangle,
                              'Save',
                              () async {
                                final f = await dl.localFile(widget.video);
                                if (f != null && context.mounted) {
                                  await SaveToPhone.toPhotos(context, f);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _action(
                              CupertinoIcons.share,
                              'Share',
                              () async {
                                final f = await dl.localFile(widget.video);
                                if (f != null && context.mounted) {
                                  await SaveToPhone.share(
                                    context,
                                    f,
                                    widget.video.title,
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (task != null && task.isActive) ...[
                      const SizedBox(height: 10),
                      _downloadProgress(task),
                    ],
                  ],
                );
              },
            ),
          ),
          if (related.isNotEmpty) ...[
            const SectionTitle('Up Next', top: 20, bottom: 12),
            for (final v in related.take(30))
              Padding(
                padding: EdgeInsets.fromLTRB(m, 0, m, 14),
                child: VideoRow(video: v, related: related),
              ),
          ],
        ],
      ),
    );
  }
}
