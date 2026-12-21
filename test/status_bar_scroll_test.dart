import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noir/home.dart';
import 'package:noir/library.dart';
import 'package:noir/models.dart';
import 'package:noir/search_page.dart';
import 'package:noir/settings.dart';
import 'package:noir/store.dart';
import 'package:noir/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mirrors the shell: the ACTIVE tab's controller is exposed through a
/// PrimaryScrollController ABOVE the Scaffold — the only ancestor
/// Scaffold's iOS status-bar tap consults. Page-local wrappers below
/// the Scaffold shadow the route controller and break the tap (the
/// reported Search bug; Home had the same defect).
Widget _shellLike(ScrollController controller, Widget page) {
  return MaterialApp(
    theme: noirTheme(Brightness.dark).copyWith(platform: TargetPlatform.iOS),
    home: PrimaryScrollController(
      controller: controller,
      child: Scaffold(body: page),
    ),
  );
}

Future<void> _expectStatusBarTapScrollsTop(
  WidgetTester tester,
  ScrollController controller,
  Widget page,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
  tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_shellLike(controller, page));
  await tester.pump(const Duration(milliseconds: 300));
  expect(controller.hasClients, isTrue);
  controller.jumpTo(controller.position.maxScrollExtent);
  await tester.pump();
  expect(controller.offset, greaterThan(0));
  // iOS sends handleScrollToTop on the status-bar channel; Scaffold
  // answers by scrolling PrimaryScrollController.maybeOf(its context).
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/status_bar',
    const JSONMethodCodec().encodeMethodCall(
      const MethodCall('handleScrollToTop'),
    ),
    (_) {},
  );
  // Scaffold animates over 1000ms; step frames (Home's skeleton pulse
  // never settles, so pumpAndSettle would time out there).
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(controller.offset, 0);
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'ageConfirmed': true,
      'themeMode': 'dark',
      'searches': [for (var i = 0; i < 20; i++) 'recent term $i'],
    });
    await Store.instance.init();
  });

  testWidgets('status-bar tap scrolls Home to top', (tester) async {
    final c = ScrollController();
    addTearDown(c.dispose);
    await _expectStatusBarTapScrollsTop(
      tester,
      c,
      HomePage(scrollController: c),
    );
  });

  testWidgets('status-bar tap scrolls Search to top', (tester) async {
    final c = ScrollController();
    addTearDown(c.dispose);
    await _expectStatusBarTapScrollsTop(
      tester,
      c,
      SearchPage(scrollController: c),
    );
  });

  testWidgets('status-bar tap scrolls Library to top', (tester) async {
    final c = ScrollController();
    addTearDown(c.dispose);
    Store.instance.favorites = [
      for (var i = 0; i < 30; i++)
        VideoItem(
          title: 'Favorite $i',
          url: 'https://example.com/v$i',
          thumb: 'https://example.com/t$i.jpg',
          seconds: 600,
        ),
    ];
    await _expectStatusBarTapScrollsTop(
      tester,
      c,
      LibraryPage(scrollController: c),
    );
  });

  testWidgets('status-bar tap scrolls Settings to top', (tester) async {
    final c = ScrollController();
    addTearDown(c.dispose);
    await _expectStatusBarTapScrollsTop(
      tester,
      c,
      SettingsPage(scrollController: c),
    );
  });
}
