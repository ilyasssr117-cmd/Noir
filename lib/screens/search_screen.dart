import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../models/video_item.dart';
import '../services/search_service.dart';
import '../services/storage_service.dart';
import '../widgets/video_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  List<VideoItem> _videos = [];
  bool _loading = false;
  bool _searched = false;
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Text('Search',
                style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: CupertinoSearchTextField(
              controller: _ctrl,
              autofocus: false,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              placeholder: 'Search videos',
              placeholderStyle: const TextStyle(color: Colors.white38, fontSize: 16),
              backgroundColor: Colors.white.withValues(alpha: 0.10),
              onSubmitted: _search,
              onChanged: (v) {
                _debounce?.cancel();
                if (v.trim().length >= 3) {
                  _debounce = Timer(const Duration(milliseconds: 700), () => _search(v));
                }
              },
            ),
          ),
          if (!_searched)
            Expanded(
              child: ListenableBuilder(
                listenable: store,
                builder: (_, __) => store.searches.isEmpty
                    ? const Center(child: Text('Type to search', style: TextStyle(color: Colors.white38)))
                    : ListView(
                        padding: const EdgeInsets.only(top: 14, bottom: 110),
                        children: [
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 18),
                            child: Text('Recent', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.w700)),
                          ),
                          ...store.searches.map((s) => ListTile(
                                leading: const Icon(CupertinoIcons.clock, color: Colors.white54),
                                title: Text(s, style: const TextStyle(color: Colors.white)),
                                onTap: () { _ctrl.text = s; _search(s); },
                              )),
                        ],
                      ),
              ),
            )
          else if (_loading && _videos.isEmpty)
            const Expanded(child: Center(child: CupertinoActivityIndicator(color: Colors.white, radius: 16)))
          else if (_videos.isEmpty)
            const Expanded(child: Center(child: Text('Nothing found', style: TextStyle(color: Colors.white54))))
          else
            Expanded(child: VideoGrid(videos: _videos)),
        ],
      ),
    );
  }
}
