import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'home_page.dart';
import 'platform_ui.dart';
import 'intro_page.dart';
import 'library_hub_page.dart';
import 'reels_page.dart';
import 'search_page.dart';
import 'services/storage_service.dart';
import 'widgets/bottom_bar.dart';
import 'widgets/mini_player_overlay.dart';
import 'widgets/settings_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await applyBrowseOrientation();
  await StorageService.instance.init();
  runApp(const NoirApp());
}

class NoirApp extends StatelessWidget {
  const NoirApp({super.key});
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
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
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          scrollBehavior: const AppScrollBehavior(),
          home: const IntroGate(child: Shell()),
        );
      },
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  AppTab _tab = AppTab.home;
  static const _pages = [HomePage(), SearchPage(), ReelsPage(), LibraryHubPage(), SettingsView()];

  @override
  Widget build(BuildContext context) {
    // Keep palette in sync with the resolved theme brightness.
    AppColors.palette =
        Theme.of(context).brightness == Brightness.dark ? Palette.dark : Palette.light;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(children: [
        IndexedStack(index: _tab.index, children: _pages),
        const MiniPlayerOverlay(),
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: AppBottomBar(tab: _tab, onChanged: (t) => setState(() => _tab = t)),
        ),
      ]),
    );
  }
}
