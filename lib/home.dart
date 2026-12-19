import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
// ScrollCacheExtent is not re-exported by cupertino_ui on Flutter 3.47.7 (CI),
// so import it explicitly; locally cupertino_ui re-exports it.
// ignore: unnecessary_import
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import 'models.dart';
import 'search.dart';
import 'buttons.dart';
import 'sources.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _category = kCategories.first;
  List<VideoItem> _videos = [];
  bool _loading = true;
  StreamSubscription<List<VideoItem>>? _sub;

  @override
  void initState() {
    super.initState();
    _load(_category);
  }

  void _load(String cat) {
    _sub?.cancel();
    setState(() {
      _category = cat;
      _loading = true;
      _videos = [];
    });
    _sub = Search.instance.stream(cat.toLowerCase(), channel: 'home').listen(
      (list) {
        if (mounted) {
          setState(() {
            _videos = list;
            _loading = false;
          });
        }
      },
      onDone: () {
        if (mounted) setState(() => _loading = false);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final m = context.margin;
    return CustomScrollView(
      physics: scrollPhysics,
      scrollCacheExtent: const ScrollCacheExtent.pixels(700),
      slivers: [
        navBar(context, 'Home'),
        CupertinoSliverRefreshControl(
          onRefresh: () async {
            await Search.instance.clearCache();
            _load(_category);
          },
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: scrollPhysics,
              padding: EdgeInsets.symmetric(horizontal: m, vertical: 3),
              itemCount: kCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final c = kCategories[i];
                final sel = c == _category;
                return NoirChip(
                  label: c,
                  selected: sel,
                  onPressed: () => _load(c),
                );
              },
            ),
          ),
        ),
        ListenableBuilder(
          listenable: store,
          builder: (_, __) {
            final history =
                store.history.where((v) => v.thumb.trim().isNotEmpty).toList();
            if (history.isEmpty) {
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            }
            final w =
                MediaQuery.sizeOf(context).shortestSide < 600 ? 220.0 : 260.0;
            return SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('Continue Watching', top: 12, bottom: 10),
                  SizedBox(
                    height: cellHeight(context, w),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: scrollPhysics,
                      padding: EdgeInsets.symmetric(horizontal: m),
                      itemCount: history.take(10).length,
                      separatorBuilder: (_, __) => const SizedBox(width: 14),
                      itemBuilder: (_, i) => SizedBox(
                        width: w,
                        child: VideoCard(
                          memWidth: 660,
                          video: history[i],
                          related: history,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        if (_videos.isEmpty)
          SliverToBoxAdapter(
            child: SectionTitle('Latest $_category',
                key: ValueKey('latest-$_category'), top: 16, bottom: 10),
          ),
        if (_loading && _videos.isEmpty)
          const SliverSkeletonGrid()
        else if (_videos.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Empty(
              icon: CupertinoIcons.exclamationmark_triangle,
              title: 'No Videos',
              hint: 'Check your connection, then try again.',
              action: 'Try Again',
              onAction: () => _load(_category),
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: SectionTitle('Latest $_category',
                key: ValueKey('latest-$_category'), top: 16, bottom: 10),
          ),
          SliverVideoGrid(
              key: ValueKey('grid-$_category'),
              videos: _videos,
              related: _videos,
            ),
        ],
      ],
    );
  }
}
