import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
// ScrollCacheExtent is not re-exported by cupertino_ui on Flutter 3.47.7 (CI),
// so import it explicitly; locally cupertino_ui re-exports it.
// ignore: unnecessary_import
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:material_ui/material_ui.dart';

import 'buttons.dart';
import 'models.dart';
import 'search.dart';
import 'store.dart';
import 'theme.dart';
import 'touch.dart';
import 'widgets.dart';

class SearchPage extends StatefulWidget {
  final bool active;

  /// Shell-owned; see HomePage.scrollController — the shell exposes the
  /// active tab's controller above its Scaffold for status-bar tap.
  final ScrollController? scrollController;
  const SearchPage({super.key, this.active = true, this.scrollController});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _minLength = 3;

  final _ctrl = TextEditingController();
  final _node = FocusNode();
  List<VideoItem> _videos = [];
  bool _loading = false, _searched = false;
  int _page = 1;
  int _maxPage = 1;
  String _query = '';
  final Map<int, List<VideoItem>> _pageCache = {};
  final Set<int> _donePages = {};
  final Map<int, double> _scrollAt = {};
  late final _scroll = widget.scrollController ?? ScrollController();
  StreamSubscription<List<VideoItem>>? _sub;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() => setState(() {}));
    _node.addListener(() => setState(() {}));
  }

  void _search(String q, {int page = 1}) {
    q = q.trim();
    if (q.length < _minLength) return;
    if (page == 1) Store.instance.addSearch(q);
    if (q != _query) {
      _pageCache.clear();
      _donePages.clear();
      _scrollAt.clear();
      _maxPage = 1;
    }
    _query = q;
    _sub?.cancel();
    // Visited page: return exactly as left, no refetch, no reorder.
    final hit = _pageCache[page];
    if (hit != null && _donePages.contains(page)) {
      setState(() {
        _loading = false;
        _searched = true;
        _page = page;
        _videos = hit;
      });
      _restoreScroll(page);
      return;
    }
    setState(() {
      _loading = true;
      _searched = true;
      _page = page;
      _videos = _pageCache[page] ?? [];
    });
    _sub = Search.instance
        .stream(
          q,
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
    if (page == _page || page < 1 || _query.isEmpty) return;
    if (_scroll.hasClients) _scrollAt[_page] = _scroll.offset;
    _search(_query, page: page);
    if (!_donePages.contains(page)) _restoreScroll(page);
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (v.trim().isEmpty) {
      _sub?.cancel();
      setState(() {
        _searched = false;
        _loading = false;
        _videos = [];
      });
      return;
    }
    if (v.trim().length >= _minLength) {
      // Old results belong to the old query: clear them NOW, not
      // after the debounce, so a stale card can never be tapped
      // under the new query text.
      if (_searched && v.trim() != _query) {
        _sub?.cancel();
        setState(() {
          _loading = true;
          _videos = [];
        });
      }
      _debounce = Timer(const Duration(milliseconds: 700), () => _search(v));
    } else if (_searched) {
      // Back under the minimum: old results must not linger under a
      // query they do not belong to.
      _sub?.cancel();
      setState(() {
        _searched = false;
        _loading = false;
        _videos = [];
      });
    }
  }

  void _clearField() {
    _debounce?.cancel();
    _sub?.cancel();
    _ctrl.clear();
    setState(() {
      _searched = false;
      _loading = false;
      _videos = [];
    });
  }

  void _cancel() {
    _clearField();
    _node.unfocus();
  }

  void _use(String term) {
    _ctrl.text = term;
    _ctrl.selection = TextSelection.collapsed(offset: term.length);
    _node.unfocus();
    _search(term);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _debounce?.cancel();
    _ctrl.dispose();
    _node.dispose();
    super.dispose();
  }

  Widget _field() {
    final focused = _node.hasFocus;
    return Row(
      children: [
        Expanded(
          child: AnimatedContainer(
            duration: Motion.normal,
            height: 44,
            decoration: BoxDecoration(
              color: N.fill,
              borderRadius: BorderRadius.circular(N.rField),
              border: Border.all(
                color: focused
                    ? N.red.withValues(alpha: 0.8)
                    : Colors.transparent,
                width: focused ? 1.2 : 0.5,
              ),
            ),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Icon(CupertinoIcons.search, size: 18, color: N.faint),
                ),
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _node,
                    maxLines: 1,
                    textInputAction: TextInputAction.search,
                    keyboardAppearance: N.dark
                        ? Brightness.dark
                        : Brightness.light,
                    cursorColor: N.red,
                    onChanged: _onChanged,
                    onSubmitted: _search,
                    style: TextStyle(color: N.text, fontSize: 16),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'Search',
                      hintStyle: TextStyle(color: N.faint, fontSize: 16),
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: Motion.quick,
                  child: _ctrl.text.isEmpty
                      ? const SizedBox(width: 11)
                      : Pressable(
                          key: const ValueKey('clear'),
                          semanticLabel: 'Clear text',
                          haptic: Haptic.selection,
                          onTap: _clearField,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 11),
                            child: Icon(
                              CupertinoIcons.xmark_circle_fill,
                              size: 18,
                              color: N.faint,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: Motion.normal,
          curve: Motion.curve,
          child: focused || _ctrl.text.isNotEmpty
              ? NoirButton(
                  label: 'Cancel',
                  style: NoirButtonStyle.tertiary,
                  onPressed: _cancel,
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _row(String term, double m, {bool deletable = true}) {
    return Padding(
      padding: EdgeInsets.only(left: m, right: m - 10),
      child: Row(
        children: [
          Expanded(
            child: Pressable(
              semanticLabel: term,
              haptic: Haptic.selection,
              pressedScale: 0.98,
              onTap: () => _use(term),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Icon(CupertinoIcons.clock, size: 18, color: N.faint),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        term,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: N.label,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (deletable)
            Pressable(
              semanticLabel: 'Remove $term',
              pressedScale: 0.85,
              onTap: () => Store.instance.removeSearch(term),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(CupertinoIcons.xmark, size: 16, color: N.faint),
              ),
            ),
        ],
      ),
    );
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
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        navBar(context, 'Search'),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(m, 8, m, 8),
            child: _field(),
          ),
        ),
        if (!_searched)
          ListenableBuilder(
            listenable: store,
            builder: (_, __) {
              final typed = _ctrl.text.trim().toLowerCase();
              final items = typed.isEmpty
                  ? store.searches
                  : store.searches
                        .where(
                          (s) =>
                              s.toLowerCase().startsWith(typed) &&
                              s.toLowerCase() != typed,
                        )
                        .take(5)
                        .toList();
              if (typed.isEmpty && items.isEmpty) {
                return const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Empty(
                    icon: CupertinoIcons.search,
                    title: 'Search NOIR',
                    hint: 'Results appear as you type.',
                  ),
                );
              }
              return SliverPadding(
                padding: EdgeInsets.only(bottom: context.dockInset),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    if (typed.isEmpty)
                      Padding(
                        padding: EdgeInsets.fromLTRB(m, 8, m - 12, 0),
                        child: Row(
                          children: [
                            Text('Recent', style: N.head),
                            const Spacer(),
                            NoirButton(
                              label: 'Clear',
                              style: NoirButtonStyle.tertiary,
                              onPressed: store.clearSearches,
                            ),
                          ],
                        ),
                      ),
                    for (final s in items) _row(s, m),
                    if (typed.isNotEmpty && typed.length < _minLength)
                      Padding(
                        padding: EdgeInsets.fromLTRB(m, 16, m, 0),
                        child: Text(
                          'Type at least three letters to search.',
                          style: N.caption,
                        ),
                      ),
                  ]),
                ),
              );
            },
          )
        else if (_loading && _videos.isEmpty)
          const SliverSkeletonGrid()
        else if (_videos.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Empty(
              icon: CupertinoIcons.search,
              title: 'No Results',
              hint: 'Try a different word or a shorter search.',
              action: 'Clear Search',
              onAction: _cancel,
            ),
          )
        else ...[
          SliverVideoGrid(
            videos: _videos,
            top: 8,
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
