import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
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
    this.centerSize = 40,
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
            if (v.isBuffering)
              const Center(
                child: CupertinoActivityIndicator(
                  radius: 16,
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

/// Transient seek/speed feedback pill ("+10s", "2x") over the video.
class SeekFlash extends StatelessWidget {
  const SeekFlash(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Double-tap seek shared by inline and fullscreen: left half -10s,
/// right half +10s, clamped, with haptic. Returns the flash label.
String doubleTapSeek(VideoPlayerController c, {required bool forward}) {
  final sec = forward ? 10 : -10;
  final pos = c.value.position + Duration(seconds: sec);
  final dur = c.value.duration;
  c.seekTo(pos < Duration.zero ? Duration.zero : (pos > dur ? dur : pos));
  if (Store.instance.haptics) HapticFeedback.selectionClick();
  return forward ? '+10s' : '-10s';
}
