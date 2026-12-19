import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noir/progress.dart';

/// 400pt-wide bar at the top-left of the surface, so fractions map to
/// round pixel offsets: 100pt = 25% of the track.
Widget _host(Widget child) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 400, child: child),
        ),
      ),
    );

NoirProgressBar _bar({
  Duration position = const Duration(seconds: 65),
  Duration duration = const Duration(seconds: 600),
  List<BufferedRange> buffered = const [],
  bool isPlaying = false,
  bool isBuffering = false,
  ValueChanged<Duration>? onSeek,
}) =>
    NoirProgressBar(
      position: position,
      duration: duration,
      buffered: buffered,
      isPlaying: isPlaying,
      isBuffering: isBuffering,
      onSeek: onSeek,
    );

/// Center of the 44pt touch track (labels sit below it).
Offset _trackAt(WidgetTester tester, double dx) {
  final rect = tester.getRect(find.byType(NoirProgressBar));
  return Offset(rect.left + dx, rect.top + 22);
}

void main() {
  test('fmtProgressTime formats and clamps', () {
    expect(fmtProgressTime(Duration.zero), '0:00');
    expect(fmtProgressTime(const Duration(seconds: 65)), '1:05');
    expect(fmtProgressTime(const Duration(seconds: 3723)), '1:02:03');
    expect(fmtProgressTime(const Duration(seconds: -5)), '0:00');
  });

  testWidgets('labels show position and remaining', (tester) async {
    await tester.pumpWidget(_host(_bar(onSeek: (_) {})));
    expect(find.text('1:05'), findsOneWidget);
    expect(find.text('-8:55'), findsOneWidget);
    // 44pt touch height for the track.
    expect(tester.getSize(find.byType(GestureDetector)).height, 44);
  });

  testWidgets('unknown duration disables the bar and labels', (tester) async {
    var seeks = 0;
    await tester.pumpWidget(
      _host(_bar(duration: Duration.zero, onSeek: (_) => seeks++)),
    );
    expect(find.text('--:--'), findsNWidgets(2));
    await tester.tapAt(_trackAt(tester, 300));
    await tester.pump();
    expect(seeks, 0);
  });

  testWidgets('tap seeks to the tapped fraction', (tester) async {
    Duration? sought;
    await tester.pumpWidget(_host(_bar(onSeek: (d) => sought = d)));
    await tester.tapAt(_trackAt(tester, 300)); // 75% of 600s
    await tester.pump();
    expect(sought, const Duration(seconds: 450));
  });

  testWidgets('drag previews, seeks only on release, at release fraction',
      (tester) async {
    Duration? sought;
    await tester.pumpWidget(_host(_bar(onSeek: (d) => sought = d)));
    final gesture = await tester.startGesture(_trackAt(tester, 40));
    await gesture.moveTo(_trackAt(tester, 200)); // 50%
    await tester.pump();
    // Preview bubble + labels follow the finger; no seek yet.
    expect(find.text('5:00'), findsWidgets);
    expect(sought, isNull);
    await gesture.up();
    await tester.pump();
    expect(sought, const Duration(seconds: 300));
  });

  testWidgets('drag clamps beyond both ends', (tester) async {
    Duration? sought;
    await tester.pumpWidget(_host(_bar(onSeek: (d) => sought = d)));

    var gesture = await tester.startGesture(_trackAt(tester, 200));
    await gesture.moveTo(_trackAt(tester, 520)); // past the right edge
    await gesture.up();
    await tester.pump();
    expect(sought, const Duration(seconds: 600));

    gesture = await tester.startGesture(_trackAt(tester, 200));
    await gesture.moveTo(_trackAt(tester, -80)); // past the left edge
    await gesture.up();
    await tester.pump();
    expect(sought, Duration.zero);
  });

  testWidgets('playing position interpolates between updates', (tester) async {
    await tester.pumpWidget(
      _host(_bar(
        position: const Duration(seconds: 10),
        isPlaying: true,
        onSeek: (_) {},
      )),
    );
    expect(find.text('0:10'), findsOneWidget);
    // No new position arrives, but the displayed time still advances.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:11'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink()); // stop the ticker
  });

  testWidgets('paused and buffering positions do not interpolate',
      (tester) async {
    await tester.pumpWidget(
      _host(_bar(position: const Duration(seconds: 10), onSeek: (_) {})),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('0:10'), findsOneWidget);

    await tester.pumpWidget(
      _host(_bar(
        position: const Duration(seconds: 10),
        isPlaying: true,
        isBuffering: true,
        onSeek: (_) {},
      )),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('0:10'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('buffered ranges render without error', (tester) async {
    await tester.pumpWidget(
      _host(_bar(
        buffered: const [
          (start: Duration.zero, end: Duration(seconds: 180)),
          (start: Duration(seconds: 300), end: Duration(seconds: 420)),
        ],
        onSeek: (_) {},
      )),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics expose a labelled slider value', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(_bar(onSeek: (_) {})));
    final node = tester.getSemantics(find.byType(NoirProgressBar));
    expect(node.label, 'Video progress');
    expect(node.value, '1:05 of 10:00');
    handle.dispose();
  });

  testWidgets('scrub release: no snap-back on stale position', (tester) async {
    Duration? sought;
    await tester.pumpWidget(_host(_bar(onSeek: (d) => sought = d)));
    // Drag to 75% (300pt of 400) and release: seek once to 7:30.
    final gesture = await tester.startGesture(_trackAt(tester, 100));
    await gesture.moveTo(_trackAt(tester, 300));
    await tester.pump();
    expect(find.text('7:30'), findsWidgets);
    await gesture.up();
    await tester.pump();
    expect(sought, const Duration(seconds: 450));
    // Platform still reports the pre-seek position: bar must stay.
    await tester.pumpWidget(_host(_bar(onSeek: (d) => sought = d)));
    await tester.pump();
    expect(find.text('7:30'), findsWidgets);
    expect(find.text('1:05'), findsNothing);
    // Player confirms near target: pending clears, position rules.
    await tester.pumpWidget(_host(
        _bar(position: const Duration(seconds: 451), onSeek: (_) {})));
    await tester.pump();
    expect(find.text('7:31'), findsWidgets);
  });
}
