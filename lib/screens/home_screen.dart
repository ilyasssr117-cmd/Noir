import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../models/video_item.dart';
import '../services/search_service.dart';
import '../services/sources.dart';
import '../widgets/video_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _category = 'Feet';
  List<VideoItem> _videos = [];
  bool _loading = true;
  StreamSubscription<List<VideoItem>>? _sub;

  @override
  void initState() {
    super.initState();
    _load(_category); // home shows videos immediately on launch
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
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 14, 18, 4),
            child: Text('NOIR',
                style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 4)),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              itemCount: kCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final c = kCategories[i];
                final sel = c == _category;
                return GestureDetector(
                  onTap: () => _load(c),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: sel ? Colors.white : Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(c,
                        style: TextStyle(
                            color: sel ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
                );
              },
            ),
          ),
          if (_loading && _videos.isEmpty)
            const Expanded(child: Center(child: CupertinoActivityIndicator(color: Colors.white, radius: 16)))
          else if (_videos.isEmpty)
            Expanded(
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Nothing found', style: TextStyle(color: Colors.white54)),
                  const SizedBox(height: 12),
                  CupertinoButton.filled(onPressed: () => _load(_category), child: const Text('Retry')),
                ]),
              ),
            )
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  SearchService.instance.clearCache();
                  _load(_category);
                },
                child: VideoGrid(videos: _videos),
              ),
            ),
        ],
      ),
    );
  }
}
