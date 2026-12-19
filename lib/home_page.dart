import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'design_tokens.dart';
import 'models/video_item.dart';
import 'services/search_service.dart';
import 'services/sources.dart';
import 'services/storage_service.dart';
import 'widgets/state_views.dart';
import 'widgets/video_card.dart';
import 'widgets/video_grid.dart';
import 'profile_page.dart';
import 'widgets/noir_logo.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _category = 'Feet';
  List<VideoItem> _videos = [];
  bool _loading = true;
  StreamSubscription<List<VideoItem>>? _sub;

  @override
  void initState() {
    super.initState();
    _load(_category); // videos immediately on launch
  }

  void _load(String cat) {
    setState(() { _category = cat; _loading = true; _videos = []; });
    _sub?.cancel();
    _sub = SearchService.instance.searchStream(cat.toLowerCase()).listen((list) {
      if (!mounted) return;
      setState(() { _videos = list; _loading = false; });
    }, onDone: () { if (mounted) setState(() => _loading = false); });
  }

  @override
  void dispose() { _sub?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return CustomScrollView(
      physics: nativeScrollPhysics(context, alwaysScrollable: true),
      slivers: [
        SliverToBoxAdapter(child: Container(
          decoration: const BoxDecoration(gradient: NoirBrand.heroWash),
          padding: EdgeInsets.fromLTRB(context.hMargin, context.safe.top + Gaps.lg, context.hMargin, Gaps.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const NoirWordmark(logoSize: 46),
              const Spacer(),
              IconButton(icon: Icon(CupertinoIcons.bell, color: AppColors.textPrimary),
                  onPressed: () => Navigator.of(context).push(adaptivePageRoute(context,
                      builder: (_) => const NotificationsPage()))),
              IconButton(icon: Icon(CupertinoIcons.person_crop_circle, color: AppColors.textPrimary),
                  onPressed: () => Navigator.of(context).push(adaptivePageRoute(context,
                      builder: (_) => const ProfilePage()))),
            ]),
            const SizedBox(height: Gaps.md),
            Text('Everything. One place.', style: AppText.body.copyWith(color: AppColors.accentForeground, fontWeight: FontWeight.w600)),
          ]),
        )),
        SliverToBoxAdapter(child: SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: nativeScrollPhysics(context),
            padding: EdgeInsets.symmetric(horizontal: context.hMargin, vertical: 6),
            itemCount: kCategories.length,
            separatorBuilder: (_, __) => const SizedBox(width: Gaps.sm),
            itemBuilder: (_, i) {
              final c = kCategories[i];
              final sel = c == _category;
              return GestureDetector(
                onTap: () => _load(c),
                child: AnimatedContainer(
                  duration: Motion.normal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.accentStrong : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: sel ? AppColors.accentStrong : AppColors.outline),
                  ),
                  child: Center(child: Text(c, style: TextStyle(
                      color: sel ? Colors.white : AppColors.textSecondary,
                      fontWeight: FontWeight.w700, fontSize: 13))),
                ),
              );
            },
          ),
        )),
        ListenableBuilder(
          listenable: store,
          builder: (_, __) {
            if (store.history.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
            return SliverToBoxAdapter(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.md, context.hMargin, Gaps.sm),
                  child: Text('Continue watching', style: AppText.headline),
                ),
                SizedBox(
                  height: 150,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: nativeScrollPhysics(context),
                    padding: EdgeInsets.symmetric(horizontal: context.hMargin),
                    itemCount: store.history.take(10).length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (_, i) => SizedBox(width: 220,
                        child: VideoCard(video: store.history[i], related: store.history)),
                  ),
                ),
              ],
            ));
          },
        ),
        SliverToBoxAdapter(child: Padding(
          padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.lg, context.hMargin, 0),
          child: Text(_category, style: AppText.headline),
        )),
        if (_loading && _videos.isEmpty)
          const SliverFillRemaining(child: SkeletonGrid())
        else if (_videos.isEmpty)
          SliverFillRemaining(child: EmptyView(
            icon: CupertinoIcons.search, title: 'Nothing found',
            message: 'Try another category.', actionLabel: 'Retry',
            onAction: () => _load(_category)))
        else
          SliverToBoxAdapter(child: SizedBox(
            height: MediaQuery.sizeOf(context).height,
            child: RefreshIndicator(
              onRefresh: () async { SearchService.instance.clearCache(); _load(_category); },
              child: VideoGrid(videos: _videos),
            ),
          )),
      ],
    );
  }
}
