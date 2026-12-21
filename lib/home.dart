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
  /// True when this is the visible tab: only then is its scroll view
  /// the primary one, so iOS status-bar tap scrolls THIS page top.
  final bool active;

  /// Owned by the shell: the shell exposes the ACTIVE tab's controller
  /// through a PrimaryScrollController ABOVE its Scaffold, which is the
  /// only place Scaffold's iOS status-bar tap looks. A page-local
  /// PrimaryScrollController below the Scaffold shadows the route's and
  /// the tap reaches a controller with no clients.
  final ScrollController? scrollController;
  const HomePage({super.key, this.active = true, this.scrollController});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _category = kCategories.first;
  List<VideoItem> _videos = [];
  bool _loading = true;
  int _page = 1;
  int _maxPage = 1;
  final Map<int, List<VideoItem>> _pageCache = {};
  final Set<int> _donePages = {};
  final Map<int, double> _scrollAt = {};
  late final _scroll = widget.scrollController ?? ScrollController();
  StreamSubscription<List<VideoItem>>? _sub;

  @override
  void initState() {
    super.initState();
    _load(_category);
  }

  void _load(String cat, {int page = 1}) {
    _sub?.cancel();
    if (cat != _category) {
      _pageCache.clear();
      _donePages.clear();
      _scrollAt.clear();
      _maxPage = 1;
    }
    // Visited page: return exactly as left, no refetch, no reorder.
    final hit = _pageCache[page];
    if (hit != null && _donePages.contains(page)) {
      setState(() {
        _category = cat;
        _page = page;
        _loading = false;
        _videos = hit;
      });
      _restoreScroll(page);
      return;
    }
    setState(() {
      _category = cat;
      _page = page;
      _loading = true;
      _videos = _pageCache[page] ?? [];
    });
    _sub = Search.instance
        .stream(
          cat.toLowerCase(),
          channel: 'home',
          page: page,
          onHasNext: (hasNext) {
            if (mounted && hasNext && _maxPage < page + 1) {
              setState(() => _maxPage = page + 1);
            }
          },
        )
        .listen(
          (list) {
            if (mounted) {
              setState(() {
                _videos = list;
                _loading = false;
                _pageCache[page] = list;
              });
            }
          },
          onDone: () {
            _donePages.add(page);
            if (mounted) setState(() => _loading = false);
          },
        );
  }

  void _restoreScroll(int page) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scrollAt[page] ?? 0);
      }
    });
  }

  void _goPage(int page) {
    if (page == _page || page < 1) return;
    if (_scroll.hasClients) _scrollAt[_page] = _scroll.offset;
    _load(_category, page: page);
    if (!_donePages.contains(page)) _restoreScroll(page);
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
      controller: _scroll,
      primary: false,
      physics: scrollPhysics,
      scrollCacheExtent: const ScrollCacheExtent.pixels(700),
      slivers: [
        navBar(context, 'Home'),
        CupertinoSliverRefreshControl(
          onRefresh: () async {
            await Search.instance.clearCache();
            _pageCache.clear();
            _donePages.clear();
            _scrollAt.clear();
            _load(_category);
          },
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            // 52px container minus 4px vertical padding on each side =
            // a 44px minimum touch target for each category chip.
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: scrollPhysics,
              padding: EdgeInsets.symmetric(horizontal: m, vertical: 4),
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
            final history = store.history
                .where((v) => v.thumb.trim().isNotEmpty)
                .toList();
            if (history.isEmpty) {
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            }
            final w = MediaQuery.sizeOf(context).shortestSide < 600
                ? 220.0
                : 260.0;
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
            child: SectionTitle(
              'Latest $_category',
              key: ValueKey('latest-$_category'),
              top: 16,
              bottom: 10,
            ),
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
            child: SectionTitle(
              'Latest $_category',
              key: ValueKey('latest-$_category'),
              top: 16,
              bottom: 10,
            ),
          ),
          SliverVideoGrid(
            key: ValueKey('grid-$_category-$_page'),
            videos: _videos,
            related: _videos,
            bottom: _maxPage > 1 ? 4 : null,
          ),
          SliverToBoxAdapter(
            child: PageBar(page: _page, maxPage: _maxPage, onPage: _goPage),
          ),
        ],
      ],
    );
  }
}
