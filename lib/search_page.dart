import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'models/video_item.dart';
import 'services/search_service.dart';
import 'services/storage_service.dart';
import 'creator_page.dart';
import 'widgets/state_views.dart';
import 'widgets/video_grid.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _ctrl = TextEditingController();
  List<VideoItem> _videos = [];
  bool _loading = false, _searched = false;
  StreamSubscription<List<VideoItem>>? _sub;
  Timer? _debounce;

  void _search(String q) {
    q = q.trim();
    if (q.isEmpty) return;
    StorageService.instance.addSearch(q);
    setState(() { _loading = true; _searched = true; _videos = []; });
    _sub?.cancel();
    _sub = SearchService.instance.searchStream(q).listen((list) {
      if (!mounted) return;
      setState(() { _videos = list; _loading = false; });
    }, onDone: () { if (mounted) setState(() => _loading = false); });
  }

  @override
  void dispose() { _sub?.cancel(); _debounce?.cancel(); _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(context.hMargin, Gaps.lg, context.hMargin, Gaps.md),
          child: Text('Search', style: AppText.display.copyWith(fontSize: 34)),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.hMargin),
          child: CupertinoSearchTextField(
            controller: _ctrl,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
            placeholder: 'Search videos',
            placeholderStyle: TextStyle(color: AppColors.textTertiary, fontSize: 16),
            backgroundColor: AppColors.surfaceHigh,
            onSubmitted: _search,
            onChanged: (v) {
              _debounce?.cancel();
              if (v.trim().length >= 3) {
                _debounce = Timer(const Duration(milliseconds: 700), () => _search(v));
              }
            },
          ),
        ),
        const SizedBox(height: Gaps.sm),
        if (_ctrl.text.trim().isNotEmpty)
          Padding(padding: EdgeInsets.symmetric(horizontal: context.hMargin),
            child: Align(alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(CupertinoIcons.person_crop_circle),
                label: Text('Open creator page: ${_ctrl.text.trim()}'),
                onPressed: () => Navigator.of(context).push(adaptivePageRoute(context,
                    builder: (_) => CreatorPage(name: _ctrl.text.trim())))))),
        const SizedBox(height: Gaps.md),
        if (!_searched)
          Expanded(child: ListenableBuilder(
            listenable: store,
            builder: (_, __) => store.searches.isEmpty
                ? const EmptyView(icon: CupertinoIcons.search, title: 'Search NOIR',
                    message: 'Exact titles come first.')
                : ListView(
                    physics: nativeScrollPhysics(context),
                    padding: const EdgeInsets.only(bottom: 120),
                    children: [
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: context.hMargin),
                        child: Row(children: [
                          Text('Recent', style: AppText.headline),
                          const Spacer(),
                          TextButton(onPressed: store.clearSearches, child: const Text('Clear')),
                        ]),
                      ),
                      for (final s in store.searches)
                        ListTile(
                          leading: Icon(CupertinoIcons.clock, color: AppColors.textTertiary),
                          title: Text(s, style: AppText.label),
                          onTap: () { _ctrl.text = s; _search(s); },
                        ),
                    ],
                  ),
          ))
        else if (_loading && _videos.isEmpty)
          const Expanded(child: SkeletonGrid())
        else if (_videos.isEmpty)
          const Expanded(child: EmptyView(icon: CupertinoIcons.search, title: 'Nothing found',
              message: 'Try different words.'))
        else
          Expanded(child: VideoGrid(videos: _videos)),
      ]),
    );
  }
}
