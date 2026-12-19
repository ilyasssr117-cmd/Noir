import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noir/main.dart';
import 'package:noir/models.dart';
import 'package:noir/search_page.dart';
import 'package:noir/settings.dart';
import 'package:noir/home.dart';
import 'package:noir/library.dart';
import 'package:noir/store.dart';
import 'package:noir/streams.dart';
import 'package:flutter/cupertino.dart';
import 'package:noir/theme.dart';
import 'package:noir/watch.dart';
import 'package:noir/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// iPhone-size surface with a home-indicator inset, like the device the
/// overlap bugs were reported on.
void _iphone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
  tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
  addTearDown(tester.view.reset);
}

/// Dock item centers at 390pt wide: dock is 350 wide, centered, 5pt
/// padding, four equal items; its center sits dockBottomGap + 31 above
/// the bottom edge.
Offset _dockItem(int i) => Offset(20 + 5 + 85 * i + 42.5, 844 - 30 - 31);

Future<void> _pumpApp(WidgetTester tester) async {
  _iphone(tester);
  await tester.pumpWidget(const NoirApp());
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _tapTab(WidgetTester tester, int i) async {
  await tester.tapAt(_dockItem(i));
  // Dock indicator animates 230ms; page switch itself is instant.
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pumpSheet(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'ageConfirmed': true,
      'themeMode': 'dark',
    });
    await Store.instance.init();
  });

  setUp(() {
    Store.instance.themeMode = 'dark';
    Store.instance.searches = [];
    Store.instance.history = [];
    Store.instance.favorites = [];
    Store.instance.autoplay = true;
    Store.instance.autoplayNext = true;
    Store.instance.haptics = true;
    Store.instance.quality = 'auto';
    Store.instance.speed = 1.0;
  });

  test('quality preference picks a real, distinct starting candidate', () {
    StreamCandidate c(String label) =>
        StreamCandidate('https://x/$label.mp4', 'g', label, 0);
    final list = [c('1080p'), c('720p'), c('360p')];
    expect(WatchPage.startIndexFor(list, 'high'), 0);
    expect(WatchPage.startIndexFor(list, 'auto'), 1);
    expect(WatchPage.startIndexFor(list, 'low'), 2);
  });

  testWidgets('each tab shows exactly one page, dock always works',
      (tester) async {
    await _pumpApp(tester);
    final pages = [HomePage, SearchPage, LibraryPage, SettingsPage];
    for (var i = 0; i < 4; i++) {
      await _tapTab(tester, i);
      for (var j = 0; j < 4; j++) {
        expect(
          find.byType(pages[j]),
          i == j ? findsOneWidget : findsNothing,
          reason: 'tab $i: page $j visibility',
        );
      }
      expect(tester.takeException(), isNull);
    }
    // And back again — entering one page must not block another.
    await _tapTab(tester, 0);
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(SettingsPage), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Dark/Light/System apply immediately and correctly',
      (tester) async {
    await _pumpApp(tester);
    await _tapTab(tester, 3);
    expect(find.byType(SettingsPage), findsOneWidget);

    Color settingsBg() {
      final box = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      return box.color;
    }

    // Starts Dark (stored): UI must be dark.
    expect(N.dark, isTrue);
    expect(settingsBg(), const Color(0xFF0B0B0D));

    Future<void> pickAppearance(String label) async {
      await tester.tap(find.text('Appearance').last);
      await _pumpSheet(tester);
      await tester.tap(find.text(label).last);
      await _pumpSheet(tester);
    }

    await pickAppearance('Light');
    expect(Store.instance.themeMode, 'light');
    expect(N.dark, isFalse, reason: 'Light selected must mean light UI');
    expect(settingsBg(), const Color(0xFFF2F2F7));
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).brightness,
      Brightness.light,
    );

    await pickAppearance('Dark');
    expect(Store.instance.themeMode, 'dark');
    expect(N.dark, isTrue, reason: 'Dark selected must mean dark UI');
    expect(settingsBg(), const Color(0xFF0B0B0D));

    // System follows the platform brightness both ways.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await pickAppearance('System');
    expect(N.dark, isFalse);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pump(const Duration(milliseconds: 600));
    expect(N.dark, isTrue);
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('search field, Cancel and grid do not overlap at 390x844',
      (tester) async {
    await _pumpApp(tester);
    await _tapTab(tester, 1);
    expect(find.byType(SearchPage), findsOneWidget);
    // Home (with its category chips) must not be painted over Search.
    expect(find.text('Slave'), findsNothing);

    await tester.enterText(find.byType(TextField), 'footjob');
    await tester.pump(const Duration(milliseconds: 350));
    final field = tester.getRect(find.byType(TextField));
    final cancel = tester.getRect(find.text('Cancel'));
    expect(field.right, lessThanOrEqualTo(cancel.left));
    expect(tester.takeException(), isNull);

    // Let the debounce + (failing, in tests) search finish.
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('video grid cells do not overlap at 390x844', (tester) async {
    _iphone(tester);
    final videos = [
      for (var i = 0; i < 8; i++)
        VideoItem(
          title: 'A fairly long video title number $i that wraps to two lines',
          url: 'https://example.com/v$i',
          thumb: 'https://example.com/t$i.jpg',
          seconds: 600 + i,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: noirTheme(Brightness.dark),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [SliverVideoGrid(videos: videos)],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final cards = find.byType(VideoCard);
    expect(cards, findsWidgets);
    final rects = [
      for (var i = 0; i < tester.widgetList(cards).length; i++)
        tester.getRect(cards.at(i)),
    ];
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(rects[i].overlaps(rects[j]), isFalse,
            reason: 'cards $i and $j overlap');
      }
    }
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('pushed Watch page returns cleanly', (tester) async {
    _iphone(tester);
    final video = VideoItem(
      title: 'One video',
      url: 'https://example.com/v0',
      thumb: 'https://example.com/t.jpg',
      seconds: 600,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: noirTheme(Brightness.dark),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverVideoGrid(videos: [video]),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byType(VideoCard).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(WatchPage), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(WatchPage), findsNothing);
    expect(find.byType(VideoCard), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('videos without a thumbnail never render as cards',
      (tester) async {
    _iphone(tester);
    VideoItem v(String title, String thumb) => VideoItem(
          title: title,
          url: 'https://example.com/$title',
          thumb: thumb,
          seconds: 600,
        );
    await tester.pumpWidget(
      MaterialApp(
        theme: noirTheme(Brightness.dark),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverVideoGrid(
                videos: [
                  v('with-thumb', 'https://example.com/a.jpg'),
                  v('no-thumb', ''),
                  v('blank-thumb', '  ')
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(VideoCard), findsOneWidget);
    expect(find.text('no-thumb'), findsNothing);
    expect(find.text('blank-thumb'), findsNothing);
    // And they are never stored into favorites/history/downloads.
    Store.instance.toggleFav(v('no-thumb', ''));
    Store.instance.addHistory(v('no-thumb', ''));
    Store.instance.addDownload(v('no-thumb', ''));
    expect(Store.instance.favorites, isEmpty);
    expect(Store.instance.history, isEmpty);
    expect(Store.instance.downloads, isEmpty);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('every Settings control has a real effect', (tester) async {
    Store.instance.searches = ['alpha', 'beta'];
    Store.instance.history = [
      VideoItem(
        title: 'h',
        url: 'https://example.com/h',
        thumb: 'https://example.com/h.jpg',
        seconds: 600,
      ),
    ];
    await _pumpApp(tester);
    await _tapTab(tester, 3);
    expect(find.byType(SettingsPage), findsOneWidget);

    // Autoplay is one popup control for both overlapping toggles.
    expect(find.text('Autoplay Next'), findsNothing);
    await tester.tap(find.text('Autoplay'));
    await _pumpSheet(tester);
    await tester.tap(find.text('Off').last);
    await _pumpSheet(tester);
    expect(Store.instance.autoplay, isFalse);
    expect(Store.instance.autoplayNext, isFalse);
    await tester.tap(find.text('Autoplay'));
    await _pumpSheet(tester);
    await tester.tap(find.text('Play on open').last);
    await _pumpSheet(tester);
    expect(Store.instance.autoplay, isTrue);
    expect(Store.instance.autoplayNext, isFalse);
    await tester.tap(find.text('Autoplay'));
    await _pumpSheet(tester);
    await tester.tap(find.text('Play on open + next').last);
    await _pumpSheet(tester);
    expect(Store.instance.autoplay, isTrue);
    expect(Store.instance.autoplayNext, isTrue);

    // Switch rows toggle by tapping the switch itself, exactly once
    // (no double toggle from the row handler).
    await tester.tap(find.byType(CupertinoSwitch).first);
    await tester.pump(const Duration(milliseconds: 600));
    expect(Store.instance.haptics, isFalse);
    await tester.tap(find.byType(CupertinoSwitch).first);
    await tester.pump(const Duration(milliseconds: 600));
    expect(Store.instance.haptics, isTrue);

    await tester.tap(find.text('Haptics'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(Store.instance.haptics, isFalse);

    // Appearance, Quality and Speed open a popup picker; choosing a
    // value applies it, and the current value carries a checkmark.
    await tester.tap(find.text('Appearance').last);
    await _pumpSheet(tester);
    expect(find.byIcon(CupertinoIcons.checkmark), findsOneWidget);
    await tester.tap(find.text('Dark').last);
    await _pumpSheet(tester);
    expect(Store.instance.themeMode, 'dark');
    await tester.ensureVisible(find.text('Quality'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Quality'));
    await _pumpSheet(tester);
    await tester.tap(find.text('High').last);
    await _pumpSheet(tester);
    expect(Store.instance.quality, 'high');
    await tester.ensureVisible(find.text('Speed'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Speed'));
    await _pumpSheet(tester);
    await tester.tap(find.text('1.25x').last);
    await _pumpSheet(tester);
    expect(Store.instance.speed, 1.25);

    // Scroll to Storage; dock must not cover the last rows.
    await Scrollable.ensureVisible(
      tester.element(find.text('Clear Search History')),
      alignment: 0.5,
    );
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('Clear Search History'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Clear').last);
    await tester.pump(const Duration(milliseconds: 600));
    expect(Store.instance.searches, isEmpty);

    await tester.tap(find.text('Clear Watch History'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Clear').last);
    await tester.pump(const Duration(milliseconds: 600));
    expect(Store.instance.history, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('no overflow at iPhone size with large Dynamic Type',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpApp(tester);
    for (var i = 0; i < 4; i++) {
      await _tapTab(tester, i);
      expect(tester.takeException(), isNull, reason: 'tab $i overflow');
    }
    await tester.drag(find.byType(SettingsPage), const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    // Last storage row must be reachable above the dock.
    final row = tester.getRect(find.text('Clear Favorites'));
    expect(row.bottom, lessThan(844 - 58));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('large titles are not clipped by the safe-area inset',
      (tester) async {
    await _pumpApp(tester);
    // Home title must sit fully below the 59pt Dynamic Island inset.
    var rect = tester.getRect(find.text('Home').first);
    expect(rect.top, greaterThanOrEqualTo(59),
        reason: 'Home title clipped by safe area: $rect');
    expect(rect.height, greaterThan(20));
    await _tapTab(tester, 3);
    rect = tester.getRect(find.text('Settings').first);
    expect(rect.top, greaterThanOrEqualTo(59),
        reason: 'Settings title clipped by safe area: $rect');
    expect(rect.height, greaterThan(20));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 1));
  });
}
