import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'glass.dart';
import 'progress.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// The one video-controls overlay, shared by the inline watch page
/// and fullscreen. Both render the SAME [VideoPlayerController] —
/// there is no second controller to drift out of sync — and this
/// widget is the only thing that rebuilds on position ticks.
///
/// Seek has exactly one mechanism: scrub the progress bar, or
/// double-tap the left/right half of the video for ∓10s (handled by
/// the parent's gesture layer). No redundant skip buttons.
class VideoControls extends StatelessWidget {
  const VideoControls({
    super.key,
    required this.controller,
    required this.onSeek,
    required this.onPlayPause,
    this.topLeading,
    this.title,
    this.topActions = const [],
    this.bottomInset = 4,
    this.horizontalInset = 14,
    this.progressLabelSize = 11,
    this.centerSize = 30,
    this.hideCenter = false,
  });

  final VideoPlayerController controller;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onPlayPause;

  /// Top-left slot (fullscreen close button). Null inline, where the
  /// page chrome already provides navigation.
  final Widget? topLeading;

  /// Shown only in fullscreen; inline the title sits under the video
  /// and repeating it over the frame is duplication.
  final String? title;
  final List<Widget> topActions;
  final double bottomInset;
  final double horizontalInset;
  final double progressLabelSize;
  final double centerSize;
  /// True while a skip indicator shows: no center pause/play flash.
  final bool hideCenter;

  @override
  Widget build(BuildContext context) {
    // Rebuilds only this overlay on controller ticks — never the
    // page, the Up Next list, or the video surface.
    return ListenableBuilder(
      listenable: controller,
      builder: (_, __) {
        final v = controller.value;
        final safe = context.safe;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Scrim keeps white controls legible over any frame.
            const Positioned.fill(child: GlassScrim.gradient()),
            Positioned(
              top: safe.top > 0 && topLeading != null ? safe.top : 2,
              left: horizontalInset - 12 + (topLeading != null ? safe.left : 0),
              right:
                  horizontalInset - 12 + (topLeading != null ? safe.right : 0),
              child: Row(
                children: [
                  if (topLeading != null) topLeading!,
                  if (title != null)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  ...topActions,
                ],
              ),
            ),
            if (hideCenter)
              const SizedBox.shrink()
            else if (v.isBuffering)
              const Center(
                child: CupertinoActivityIndicator(
                  radius: 14,
                  color: Colors.white,
                ),
              )
            else
              Center(
                child: Glyph(
                  v.isPlaying
                      ? CupertinoIcons.pause_fill
                      : CupertinoIcons.play_fill,
                  size: centerSize,
                  onTap: onPlayPause,
                  label: v.isPlaying ? 'Pause' : 'Play',
                ),
              ),
            Positioned(
              left: horizontalInset + (topLeading != null ? safe.left : 0),
              right: horizontalInset + (topLeading != null ? safe.right : 0),
              bottom: bottomInset,
              child: ControllerProgressBar(
                controller: controller,
                labelFontSize: progressLabelSize,
                onSeek: onSeek,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Accumulating double-tap skip: repeated taps on the same side
/// within the indicator window add up (+10, +20, +30); switching
/// side restarts. Pure, so it is unit-testable.
int accumulateSkip(int current, bool? currentForward, bool forward) =>
    currentForward == forward ? current + 10 : 10;

/// YouTube-style skip indicator: +Ns on the RIGHT half, -Ns on the
/// LEFT half, never center. Fades out on its own; [text] null hides.
class SeekFlash extends StatelessWidget {
  const SeekFlash(this.text, {super.key, this.forward});
  final String text;

  /// true = right half (+), false = left half (-), null = center
  /// (speed/fit feedback only).
  final bool? forward;

  @override
  Widget build(BuildContext context) {
    final align = switch (forward) {
      true => const Alignment(0.5, 0),
      false => const Alignment(-0.5, 0),
      null => Alignment.center,
    };
    return IgnorePointer(
      child: Align(
        alignment: align,
        child: TweenAnimationBuilder<double>(
          key: ValueKey('$text-$forward'),
          tween: Tween(begin: 1, end: 0),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 700),
          curve: const Interval(0.55, 1, curve: Curves.easeOut),
          builder: (_, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (forward != null) ...[
                  Icon(
                    forward!
                        ? CupertinoIcons.forward_fill
                        : CupertinoIcons.backward_fill,
                    color: Colors.white,
                    size: 15,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pending seek target for rapid double-taps. Controller position
/// updates asynchronously, so calculating each tap from
/// c.value.position can send three seeks to nearly the same place
/// while the indicator claims +30s. Each tap instead advances from
/// the last REQUESTED target; the chain expires with the indicator
/// window, and a scrub/direction change rebases honestly.
class SeekAccumulator {
  Duration? _pending;
  DateTime? _at;
  bool? _forward;
  static const window = Duration(milliseconds: 700);

  void reset() {
    _pending = null;
    _at = null;
    _forward = null;
  }

  /// Next seek destination for one tap, clamped to [0, duration].
  Duration next({
    required Duration position,
    required Duration duration,
    required bool forward,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final chained =
        _pending != null &&
        _at != null &&
        _forward == forward &&
        t.difference(_at!) <= window;
    // A direction change starts a fresh ±10s operation from the actual
    // controller position. It must not undo the previous pending skip.
    final base = chained ? _pending! : position;
    var target = base + Duration(seconds: forward ? 10 : -10);
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration;
    _pending = target;
    _at = t;
    _forward = forward;
    return target;
  }
}

/// Double-tap seek shared by inline and fullscreen: left half -10s,
/// right half +10s, clamped, with haptic. Returns the flash label.
String doubleTapSeek(
  VideoPlayerController c, {
  required bool forward,
  SeekAccumulator? accumulator,
}) {
  final target =
      accumulator?.next(
        position: c.value.position,
        duration: c.value.duration,
        forward: forward,
      ) ??
      () {
        final pos =
            c.value.position + Duration(seconds: forward ? 10 : -10);
        final dur = c.value.duration;
        return pos < Duration.zero ? Duration.zero : (pos > dur ? dur : pos);
      }();
  c.seekTo(target);
  if (Store.instance.haptics) HapticFeedback.selectionClick();
  return forward ? '+10s' : '-10s';
}
