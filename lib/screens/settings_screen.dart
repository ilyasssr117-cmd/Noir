import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../services/search_service.dart';
import '../services/storage_service.dart';
import 'library_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Widget _tile(BuildContext c, IconData icon, String title, {String? sub, VoidCallback? onTap, Widget? trailing}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        leading: Icon(icon, color: Colors.white),
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        subtitle: sub == null ? null : Text(sub, style: const TextStyle(color: Colors.white38, fontSize: 12)),
        trailing: trailing ?? const Icon(CupertinoIcons.chevron_right, color: Colors.white38, size: 18),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: store,
        builder: (_, __) => ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 14, 18, 12),
              child: Text('Settings',
                  style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
            ),
            _tile(context, CupertinoIcons.heart, 'Favorites',
                sub: '${store.favorites.length} videos',
                onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute(builder: (_) => const LibraryScreen(favorites: true)))),
            _tile(context, CupertinoIcons.clock, 'History',
                sub: '${store.history.length} watched',
                onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute(builder: (_) => const LibraryScreen(favorites: false)))),
            const SizedBox(height: 14),
            _tile(context, CupertinoIcons.play_circle, 'Autoplay',
                trailing: CupertinoSwitch(value: store.autoplay, onChanged: store.setAutoplay)),
            _tile(context, CupertinoIcons.eye_slash, 'Blur thumbnails',
                trailing: CupertinoSwitch(value: store.blurThumbs, onChanged: store.setBlur)),
            _tile(context, CupertinoIcons.slider_horizontal_3, 'Quality',
                sub: store.quality,
                onTap: () {
                  final order = ['auto', 'high', 'low'];
                  store.setQuality(order[(order.indexOf(store.quality) + 1) % order.length]);
                }),
            const SizedBox(height: 14),
            _tile(context, CupertinoIcons.trash, 'Clear cache & library',
                onTap: () async {
                  SearchService.instance.clearCache();
                  await store.clearAll();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('Cleared')));
                  }
                }),
            const SizedBox(height: 22),
            const Center(
              child: Text('NOIR 1.0.0',
                  style: TextStyle(color: Colors.white24, letterSpacing: 2, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}
