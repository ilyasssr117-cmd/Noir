import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import 'buttons.dart';
import 'dock.dart';
import 'home.dart';
import 'library.dart';
import 'player.dart';
import 'search_page.dart';
import 'settings.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Decoded-image memory ceiling: thumbnails are small, so this holds far
  // more than a screenful while keeping RAM predictable.
  PaintingBinding.instance.imageCache
    ..maximumSize = 160
    ..maximumSizeBytes = 56 << 20;
  await browseOrientation();
  await Store.instance.init();
  runApp(const NoirApp());
}

class NoirApp extends StatelessWidget {
  const NoirApp({super.key});
  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (_, __) {
        final mode = switch (store.themeMode) {
          'light' => ThemeMode.light,
          'system' => ThemeMode.system,
          _ => ThemeMode.dark,
        };
        return MaterialApp(
          title: 'NOIR',
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: noirTheme(Brightness.light),
          darkTheme: noirTheme(Brightness.dark),
          // No animated theme cross-fade: the palette is global, so the
          // switch must land in one frame, everywhere, at once.
          themeAnimationDuration: Duration.zero,
          builder: (context, child) {
            final brightness = Theme.of(context).brightness;
            N.dark = brightness == Brightness.dark;
            // Dynamic Type: respected, clamped so layouts never overlap.
            final mq = MediaQuery.of(context);
            return BrightnessScope(
              brightness: brightness,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: N.dark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark,
                child: MediaQuery(
                  data: mq.copyWith(
                    textScaler: mq.textScaler.clamp(
                      minScaleFactor: 0.85,
                      maxScaleFactor: 1.3,
                    ),
                  ),
                  child: child!,
                ),
              ),
            );
          },
          home: store.ageConfirmed ? const Shell() : const AgeGate(),
        );
      },
    );
  }
}

class AgeGate extends StatelessWidget {
  const AgeGate({super.key});
  @override
  Widget build(BuildContext context) {
    BrightnessScope.of(context); // rebuild with the palette on theme change
    return Scaffold(
      backgroundColor: N.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: context.margin + 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const NoirMark(size: 84),
                  const SizedBox(height: 20),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'NOIR',
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 4,
                            color: N.text,
                          ),
                        ),
                        const TextSpan(
                          text: '.',
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            color: N.red,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Adults only',
                    style: N.title.copyWith(fontSize: 28),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'By continuing you confirm you are 18 or older.',
                    style: N.body.copyWith(fontSize: 17),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  NoirButton(
                    label: 'I am 18+ — Enter',
                    expand: true,
                    onPressed: Store.instance.setAge,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  NoirTab _tab = NoirTab.home;
  bool _minimized = false;

  /// One scroll controller per tab, owned here so the shell can expose
  /// the ACTIVE tab's controller through a PrimaryScrollController
  /// ABOVE the Scaffold. That is the only ancestor Scaffold's iOS
  /// status-bar tap consults (PrimaryScrollController.maybeOf on the
  /// Scaffold's own context): page-local wrappers below the Scaffold
  /// shadow the route's controller, leaving the tap with no clients.
  final _scrollControllers = [for (var i = 0; i < 4; i++) ScrollController()];

  @override
  void dispose() {
    for (final c in _scrollControllers) {
      c.dispose();
    }
    super.dispose();
  }

  /// One widget set per brightness. Reusing the same instances keeps tab
  /// switches and dock minimize from rebuilding pages; switching
  /// brightness hands the elements fresh instances, so every page rebuilds
  /// with the new palette (state survives: same types, no keys).
  final _pagesByBrightness = <Brightness, List<Widget>>{};

  List<Widget> _pages(Brightness b) {
    // Fresh instances each build: palette rebuild + active-tab flag
    // for status-bar scroll-to-top (state survives: same types).
    _pagesByBrightness[b] = [
      HomePage(
        active: _tab == NoirTab.home,
        scrollController: _scrollControllers[NoirTab.home.index],
      ),
      SearchPage(
        active: _tab == NoirTab.search,
        scrollController: _scrollControllers[NoirTab.search.index],
      ),
      LibraryPage(
        active: _tab == NoirTab.library,
        scrollController: _scrollControllers[NoirTab.library.index],
      ),
      SettingsPage(
        active: _tab == NoirTab.settings,
        scrollController: _scrollControllers[NoirTab.settings.index],
      ),
    ];
    return _pagesByBrightness[b]!;
  }

  void _select(NoirTab t) {
    if (t == _tab) return;
    setState(() {
      _tab = t;
      _minimized = false;
    });
  }

  /// Scrolling a feed down shrinks the dock; scrolling up (or reaching the
  /// top) brings it back.
  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final down =
        n.direction == ScrollDirection.reverse && n.metrics.pixels > 60;
    final up = n.direction == ScrollDirection.forward || n.metrics.pixels <= 0;
    if (down && !_minimized) {
      setState(() => _minimized = true);
    } else if (up && _minimized) {
      setState(() => _minimized = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // The keyboard covers the dock, as in system apps.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final brightness = BrightnessScope.of(context);
    return PrimaryScrollController(
      controller: _scrollControllers[_tab.index],
      child: Scaffold(
        backgroundColor: N.bg,
        body: Stack(
          children: [
            // Exactly one page is painted and hit-testable; the rest are
            // offstage (state kept: scroll position, loaded feeds). The
            // previous Stack+AnimatedOpacity+TickerMode froze the outgoing
            // page mid-fade — its ticker was disabled — so it stayed painted
            // over the incoming page and tabs appeared not to switch.
            Positioned.fill(
              child: NotificationListener<UserScrollNotification>(
                onNotification: _onScroll,
                child: IndexedStack(
                  index: _tab.index,
                  sizing: StackFit.expand,
                  children: [
                    // Hidden tabs keep state but their tickers pause:
                    // no skeleton pulse / animations burning frames
                    // off-screen. (IndexedStack, not opacity: exactly
                    // one page is painted and hit-testable.)
                    for (var i = 0; i < 4; i++)
                      TickerMode(
                        enabled: i == _tab.index,
                        child: _pages(brightness)[i],
                      ),
                  ],
                ),
              ),
            ),
            if (!keyboard)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: NoirDock(
                  selected: _tab,
                  minimized: _minimized,
                  onSelect: _select,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
