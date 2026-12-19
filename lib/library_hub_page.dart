import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'collections_page.dart';
import 'creator_page.dart';
import 'downloads_page.dart';
import 'library_page.dart';
import 'profile_page.dart';
import 'services/storage_service.dart';
import 'widgets/glass.dart';
import 'widgets/noir_logo.dart';

/// Library hub (idea parity): favorites, history, downloads, collections,
/// followed creators, reel favorites, profile.
class LibraryHubPage extends StatelessWidget {
  const LibraryHubPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    Widget row(IconData icon, String title, String sub, Widget page) => ListTile(
          leading: Container(width: 40, height: 40,
              decoration: BoxDecoration(color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: AppColors.accentForeground, size: 20)),
          title: Text(title, style: AppText.label),
          subtitle: Text(sub, style: AppText.body),
          trailing: Icon(CupertinoIcons.chevron_right, color: AppColors.textTertiary, size: 16),
          onTap: () => Navigator.of(context).push(adaptivePageRoute(context, builder: (_) => page)),
        );
    return SafeArea(bottom: false, child: ListenableBuilder(listenable: store,
      builder: (_, __) => ListView(
        physics: nativeScrollPhysics(context, alwaysScrollable: true),
        padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.lg, context.hMargin, 140),
        children: [
          Row(children: [
            const NoirLogo(size: 44),
            const SizedBox(width: 14),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(store.profileName, style: AppText.headline),
              Text('Your library', style: AppText.body),
            ]),
          ]),
          const SizedBox(height: Gaps.xl),
          GlassSurface(borderRadius: Radii.card, child: Column(children: [
            row(CupertinoIcons.heart_fill, 'Favorites', '${store.favorites.length} videos',
                const LibraryPage(favorites: true)),
            row(CupertinoIcons.clock_fill, 'History', '${store.history.length} watched',
                const LibraryPage(favorites: false)),
            row(CupertinoIcons.arrow_down_circle_fill, 'Downloads',
                '${store.downloads.length} offline', const DownloadsPage()),
            row(CupertinoIcons.collections_solid, 'Collections',
                '${store.collections.length} lists', const CollectionsPage()),
            row(CupertinoIcons.play_rectangle_fill, 'Reel favorites',
                '${store.reelFavorites.length} reels', const LibraryPage(favorites: true)),
          ])),
          const SizedBox(height: Gaps.lg),
          Text('Following', style: AppText.headline),
          const SizedBox(height: Gaps.sm),
          if (store.followedCreators.isEmpty)
            Text('Follow a creator from their page and they appear here.', style: AppText.body)
          else
            for (final name in store.followedCreators)
              ListTile(
                leading: CircleAvatar(backgroundColor: AppColors.accentSoft,
                    child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                        style: TextStyle(color: AppColors.accentForeground))),
                title: Text(name, style: AppText.label),
                onTap: () => Navigator.of(context).push(adaptivePageRoute(context,
                    builder: (_) => CreatorPage(name: name))),
              ),
          const SizedBox(height: Gaps.lg),
          GlassSurface(borderRadius: Radii.card, child: Column(children: [
            row(CupertinoIcons.person_crop_circle_fill, 'Profile', store.profileName,
                const ProfilePage()),
            row(CupertinoIcons.bell_fill, 'Notifications',
                '${store.notifications.length} updates', const NotificationsPage()),
          ])),
        ],
      )));
  }
}
