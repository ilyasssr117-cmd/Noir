import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoActionSheet, CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noir/buttons.dart';
import 'package:noir/dock.dart';
import 'package:noir/glass.dart';
import 'package:noir/models.dart';
import 'package:noir/settings.dart';
import 'package:noir/store.dart';
import 'package:noir/theme.dart';
import 'package:noir/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child, {bool highContrast = false, double scale = 1}) {
  return MaterialApp(
    theme: noirTheme(Brightness.dark),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        highContrast: highContrast,
        textScaler: TextScaler.linear(scale),
      ),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'ageConfirmed': true,
      'themeMode': 'dark',
    });
    await Store.instance.init();
  });

  testWidgets('glass blurs normally, opaque on Increase Contrast',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const GlassSurface(child: SizedBox(width: 100, height: 40)),
    ));
    expect(find.byType(BackdropFilter), findsOneWidget);

    await tester.pumpWidget(_wrap(
      const GlassSurface(child: SizedBox(width: 100, height: 40)),
      highContrast: true,
    ));
    expect(find.byType(BackdropFilter), findsNothing,
        reason: 'Reduce Transparency / Increase Contrast = opaque');
  });

  testWidgets('round button on a glass bar does not nest a blur',
      (tester) async {
    await tester.pumpWidget(_wrap(
      PageBackButton(onGlass: true, onPressed: () {}),
    ));
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.pumpWidget(_wrap(
      RoundIconButton(
        icon: CupertinoIcons.play_fill,
        label: 'Play',
        onTap: () {},
      ),
    ));
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('settings: Storage & Data consolidates every clear action',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(const SettingsPage()));
    await tester.pump(const Duration(milliseconds: 300));
    // One Autoplay control, no overlapping second toggle.
    expect(find.text('Autoplay'), findsOneWidget);
    expect(find.text('Autoplay Next'), findsNothing);
    await tester.drag(find.byType(SettingsPage), const Offset(0, -700));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('STORAGE & DATA'), findsOneWidget);
    for (final label in [
      'Clear Cache',
      'Clear Search History',
      'Clear Watch History',
      'Clear Favorites',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('cards carry no heart overlay; long-press does nothing',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final video = VideoItem(
      title: 'One video',
      url: 'https://example.com/v0',
      thumb: 'https://example.com/t.jpg',
      seconds: 600,
    );
    await tester.pumpWidget(_wrap(
      Padding(
        padding: const EdgeInsets.all(16),
        child: SizedBox(width: 170, child: VideoCard(video: video)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(CupertinoIcons.heart), findsNothing);
    expect(find.byIcon(CupertinoIcons.heart_fill), findsNothing);
    await tester.longPress(find.byType(VideoCard));
    await tester.pump(const Duration(milliseconds: 600));
    // No context menu: Favorite lives on the watch page only.
    expect(find.text('Add to Favorites'), findsNothing);
    expect(find.byType(CupertinoActionSheet), findsNothing);
    expect(Store.instance.isFav(video), isFalse);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('action labels never overflow at 320pt, Dynamic Type 1.3',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(
      const Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: NoirButton(
                    label: 'Favorite',
                    icon: CupertinoIcons.heart,
                    style: NoirButtonStyle.secondary,
                    expand: true,
                    onPressed: null,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: NoirButton(
                    label: 'Download',
                    icon: CupertinoIcons.arrow_down_circle,
                    style: NoirButtonStyle.secondary,
                    expand: true,
                    onPressed: null,
                  ),
                ),
              ],
            ),
            SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: NoirButton(
                    label: 'Save',
                    icon: CupertinoIcons.photo_on_rectangle,
                    style: NoirButtonStyle.secondary,
                    expand: true,
                    onPressed: null,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: NoirButton(
                    label: 'Share',
                    icon: CupertinoIcons.share,
                    style: NoirButtonStyle.secondary,
                    expand: true,
                    onPressed: null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      scale: 1.3,
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    for (final label in ['Favorite', 'Download', 'Save', 'Share']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('RTL layout does not break cards or settings rows',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(
      const Directionality(
        textDirection: TextDirection.rtl,
        child: SettingsPage(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dock: finger drag across selects, no long-press',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    NoirTab? picked;
    await tester.pumpWidget(_wrap(
      Align(
        alignment: Alignment.bottomCenter,
        child: NoirDock(
          selected: NoirTab.home,
          onSelect: (t) => picked = t,
        ),
      ),
    ));
    await tester.pump();
    final dock = find.byType(NoirDock);
    final rect = tester.getRect(dock);
    // Put finger on Home, slide to Settings, release.
    final gesture = await tester.startGesture(
        Offset(rect.left + 60, rect.center.dy));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(const Offset(27, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump();
    expect(picked, NoirTab.settings);
  });
}
