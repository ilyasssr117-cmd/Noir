import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

import 'theme.dart';

/// A buffered span of the video, in absolute positions.
typedef BufferedRange = ({Duration start, Duration end});

/// `1:05`, `1:02:03`. Negative durations clamp to `0:00`.
String fmtProgressTime(Duration d) {
  if (d.isNegative) d = Duration.zero;
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
  return '${h > 0 ? '$h:' : ''}$mm:${s.toString().padLeft(2, '0')}';
}

/// NOIR progress bar: smooth interpolated position, buffered ranges,
/// drag scrubbing with a preview label, tap to seek.
///
/// Pure value widget — it knows nothing about [VideoPlayerController],
/// so it is directly widget-testable. Use [ControllerProgressBar] to
/// bind it to a controller. A zero/negative [duration] means "unknown":
/// the bar is disabled and the labels read `--:--`.
class NoirProgressBar extends StatefulWidget {
  const NoirProgressBar({
    super.key,
    required this.position,
    required this.duration,
    this.buffered = const [],
    this.isPlaying = false,
    this.isBuffering = false,
    this.playbackSpeed = 1,
    this.onSeek,
    this.labelFontSize = 11,
  });

  final Duration position;
  final Duration duration;
  final List<BufferedRange> buffered;

  /// While playing (and not buffering) the displayed position is
  /// interpolated between the coarse position updates the platform
  /// sends, so the bar glides instead of stepping or sitting at 0.
  final bool isPlaying;
  final bool isBuffering;
  final double playbackSpeed;

  /// Called once, on tap or drag release, with the clamped target.
  /// Null disables seeking.
  final ValueChanged<Duration>? onSeek;

  final double labelFontSize;

  @override
  State<NoirProgressBar> createState() => _NoirProgressBarState();
}

class _NoirProgressBarState extends State<NoirProgressBar>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;

  // Interpolation base: displayed = _basePos + (elapsed - _baseElapsed)
  // * speed, rebased whenever the reported position jumps (seek, stall
  // recovery) or playback state changes.
  Duration _basePos = Duration.zero;
  Duration _baseElapsed = Duration.zero;

  /// Non-null while the finger is down; drag state always wins over
  /// the ticker and over incoming position updates.
  double? _dragFraction;

  /// Seek target awaiting platform confirmation. Until the reported
  /// position lands near it (or a timeout), stale pre-seek updates
  /// must not move the bar: that was the snap-back-then-jump bug.
  Duration? _pendingTarget;
  DateTime? _pendingSince;

  bool get _known => widget.duration > Duration.zero;
  bool get _canSeek => _known && widget.onSeek != null;
  bool get _interpolating =>
      widget.isPlaying &&
      !widget.isBuffering &&
      _known &&
      _dragFraction == null;

  @override
  void initState() {
    super.initState();
    _basePos = widget.position;
    _ticker = createTicker((elapsed) {
      if (!mounted) return;
      setState(() => _elapsed = elapsed);
    });
    _syncTicker();
  }

  @override
  void didUpdateWidget(NoirProgressBar old) {
    super.didUpdateWidget(old);
    if (_pendingTarget != null) {
      final confirmed =
          (widget.position - _pendingTarget!).abs() <=
              const Duration(milliseconds: 1500);
      final expired = _pendingSince != null &&
          DateTime.now().difference(_pendingSince!) >
              const Duration(seconds: 5);
      if (confirmed || expired) {
        _pendingTarget = null;
        _pendingSince = null;
        _basePos = widget.position;
        _baseElapsed = _elapsed;
      }
      // While pending, ignore stale positions entirely.
      _syncTicker();
      return;
    }
    final jumped = (widget.position - _predicted()).abs() >
        const Duration(milliseconds: 700);
    if (jumped ||
        widget.isPlaying != old.isPlaying ||
        widget.isBuffering != old.isBuffering ||
        widget.playbackSpeed != old.playbackSpeed) {
      _basePos = widget.position;
      _baseElapsed = _elapsed;
    }
    _syncTicker();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _syncTicker() {
    if (_interpolating && !_ticker.isActive) {
      _ticker.start();
    } else if (!_interpolating && _ticker.isActive) {
      _ticker.stop();
      // Ticker elapsed restarts from zero on the next start; rebase so
      // the prediction math stays consistent.
      _elapsed = Duration.zero;
      _basePos = widget.position;
      _baseElapsed = Duration.zero;
    }
  }

  Duration _predicted() {
    if (!widget.isPlaying || widget.isBuffering) return widget.position;
    final dt = (_elapsed - _baseElapsed) * widget.playbackSpeed;
    var pos = _basePos + dt;
    // Never run far ahead of the last reported position: if updates
    // stop (frozen stream), the bar stalls near reality instead of
    // gliding to the end on its own.
    final cap = widget.position +
        Duration(milliseconds: (2000 * widget.playbackSpeed).round());
    if (pos > cap) pos = cap;
    if (pos.isNegative) pos = Duration.zero;
    if (_known && pos > widget.duration) pos = widget.duration;
    return pos;
  }

  Duration get _displayPos {
    if (!_known) return Duration.zero;
    if (_dragFraction != null) {
      return widget.duration * _dragFraction!;
    }
    if (_pendingTarget != null) {
      // Sit at the drop point (gliding forward if playing) until the
      // player confirms; never snap back to the pre-seek position.
      if (!widget.isPlaying || widget.isBuffering) return _pendingTarget!;
      final dt = (_elapsed - _baseElapsed) * widget.playbackSpeed;
      final pos = _pendingTarget! + dt;
      return pos > widget.duration ? widget.duration : pos;
    }
    return _interpolating ? _predicted() : widget.position;
  }

  double _fractionAt(double dx, double width) =>
      width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0);

  void _seekToFraction(double fraction) {
    if (!_canSeek) return;
    final target = widget.duration * fraction.clamp(0.0, 1.0);
    // Rebase + mark pending so the bar sits at the target while the
    // platform catches up, instead of snapping back on stale updates.
    _pendingTarget = target;
    _pendingSince = DateTime.now();
    _basePos = target;
    _baseElapsed = _elapsed;
    widget.onSeek!(target);
  }

  @override
  Widget build(BuildContext context) {
    final known = _known;
    final display = _displayPos;
    final remaining = known ? widget.duration - display : Duration.zero;
    final labelStyle = TextStyle(
      color: Colors.white70,
      fontSize: widget.labelFontSize,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      slider: true,
      enabled: _canSeek,
      label: 'Video progress',
      value: known
          ? '${fmtProgressTime(display)} of ${fmtProgressTime(widget.duration)}'
          : 'Unknown duration',
      increasedValue: known
          ? '${fmtProgressTime(display + const Duration(seconds: 10) > widget.duration ? widget.duration : display + const Duration(seconds: 10))} of ${fmtProgressTime(widget.duration)}'
          : null,
      decreasedValue: known
          ? '${fmtProgressTime(display - const Duration(seconds: 10))} of ${fmtProgressTime(widget.duration)}'
          : null,
      onIncrease: _canSeek
          ? () => _seekToFraction(
                (display + const Duration(seconds: 10)).inMilliseconds /
                    widget.duration.inMilliseconds,
              )
          : null,
      onDecrease: _canSeek
          ? () => _seekToFraction(
                (display - const Duration(seconds: 10)).inMilliseconds /
                    widget.duration.inMilliseconds,
              )
          : null,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth;
                final fraction = known
                    ? (display.inMilliseconds / widget.duration.inMilliseconds)
                        .clamp(0.0, 1.0)
                    : 0.0;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragDown: _canSeek
                      ? (d) => setState(
                            () => _dragFraction =
                                _fractionAt(d.localPosition.dx, width),
                          )
                      : null,
                  onHorizontalDragStart: _canSeek
                      ? (d) => setState(
                            () => _dragFraction =
                                _fractionAt(d.localPosition.dx, width),
                          )
                      : null,
                  onHorizontalDragUpdate: _canSeek
                      ? (d) => setState(
                            () => _dragFraction =
                                _fractionAt(d.localPosition.dx, width),
                          )
                      : null,
                  onHorizontalDragEnd: _canSeek
                      ? (_) {
                          final f = _dragFraction;
                          setState(() => _dragFraction = null);
                          if (f != null) _seekToFraction(f);
                          _syncTicker();
                        }
                      : null,
                  onHorizontalDragCancel: () {
                    if (_dragFraction != null) {
                      setState(() => _dragFraction = null);
                      _syncTicker();
                    }
                  },
                  onTapUp: _canSeek
                      ? (d) {
                          setState(() => _dragFraction = null);
                          _seekToFraction(
                            _fractionAt(d.localPosition.dx, width),
                          );
                          _syncTicker();
                        }
                      : null,
                  child: SizedBox(
                    height: 44, // full touch target, track centered in it
                    width: width,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _BarPainter(
                              fraction: fraction,
                              buffered: known
                                  ? [
                                      for (final r in widget.buffered)
                                        (
                                          (r.start.inMilliseconds /
                                                  widget
                                                      .duration.inMilliseconds)
                                              .clamp(0.0, 1.0),
                                          (r.end.inMilliseconds /
                                                  widget
                                                      .duration.inMilliseconds)
                                              .clamp(0.0, 1.0),
                                        ),
                                    ]
                                  : const [],
                              dragging: _dragFraction != null,
                              enabled: known,
                            ),
                          ),
                        ),
                        if (_dragFraction != null && known)
                          Positioned(
                            bottom: 34,
                            left: (fraction * width - 30)
                                .clamp(0.0, (width - 60).clamp(0.0, width)),
                            width: 60,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  fmtProgressTime(display),
                                  style: labelStyle.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  known ? fmtProgressTime(display) : '--:--',
                  style: labelStyle,
                ),
                Text(
                  known
                      ? '-${fmtProgressTime(remaining.isNegative ? Duration.zero : remaining)}'
                      : '--:--',
                  style: labelStyle,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.fraction,
    required this.buffered,
    required this.dragging,
    required this.enabled,
  });

  final double fraction;
  final List<(double, double)> buffered;
  final bool dragging;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final trackH = dragging ? 5.0 : 3.0;
    final cy = size.height / 2;
    final radius = Radius.circular(trackH / 2);
    RRect span(double from, double to) => RRect.fromRectAndRadius(
          Rect.fromLTRB(
            from * size.width,
            cy - trackH / 2,
            to * size.width,
            cy + trackH / 2,
          ),
          radius,
        );

    canvas.drawRRect(
      span(0, 1),
      Paint()..color = Colors.white24,
    );
    final bufferedPaint = Paint()..color = Colors.white38;
    for (final (start, end) in buffered) {
      if (end > start) canvas.drawRRect(span(start, end), bufferedPaint);
    }
    if (fraction > 0) {
      canvas.drawRRect(
        span(0, fraction),
        Paint()..color = enabled ? N.red : Colors.white38,
      );
    }
    final thumbX = (fraction * size.width).clamp(0.0, size.width);
    canvas.drawCircle(
      Offset(thumbX, cy),
      dragging ? 9 : 6,
      Paint()..color = enabled ? N.red : Colors.white38,
    );
    if (dragging) {
      canvas.drawCircle(
        Offset(thumbX, cy),
        9,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      fraction != old.fraction ||
      dragging != old.dragging ||
      enabled != old.enabled ||
      buffered.length != old.buffered.length ||
      buffered.toString() != old.buffered.toString();
}

/// [NoirProgressBar] bound to a [VideoPlayerController]. Rebuilds only
/// itself on controller ticks. [onSeek] overrides the default
/// `controller.seekTo` (e.g. so the watch page can note the seek for
/// its stuck-stream watchdog).
class ControllerProgressBar extends StatefulWidget {
  const ControllerProgressBar({
    super.key,
    required this.controller,
    this.onSeek,
    this.labelFontSize = 11,
  });

  final VideoPlayerController controller;
  final ValueChanged<Duration>? onSeek;
  final double labelFontSize;

  @override
  State<ControllerProgressBar> createState() => _ControllerProgressBarState();
}

class _ControllerProgressBarState extends State<ControllerProgressBar> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_tick);
  }

  @override
  void didUpdateWidget(ControllerProgressBar old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_tick);
      widget.controller.addListener(_tick);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_tick);
    super.dispose();
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.controller.value;
    return NoirProgressBar(
      position: v.position,
      duration: v.isInitialized ? v.duration : Duration.zero,
      buffered: [
        for (final r in v.buffered) (start: r.start, end: r.end),
      ],
      isPlaying: v.isPlaying,
      isBuffering: v.isBuffering,
      playbackSpeed: v.playbackSpeed,
      labelFontSize: widget.labelFontSize,
      onSeek: widget.onSeek ??
          (target) {
            widget.controller.seekTo(target);
          },
    );
  }
}
