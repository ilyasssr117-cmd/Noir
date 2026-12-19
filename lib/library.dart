import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'buttons.dart';
import 'download.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  int _tab = 0; // 0 favorites, 1 history, 2 downloads

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final dl = Downloads.instance;
    final m = context.margin;
    return ListenableBuilder(
      listenable: Listenable.merge([store, dl]),
      builder: (_, __) {
        final active = dl.tasks.where((t) => !t.done).toList();
        final list = _tab == 0 ? store.favorites : store.history;
        final empty = _tab == 2
            ? active.isEmpty && store.downloads.isEmpty
            : list.isEmpty;
        return CustomScrollView(
          physics: scrollPhysics,
          slivers: [
            navBar('Library'),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(m, 8, m, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: NoirSegmented<int>(
                    value: _tab,
                    options: const [
                      (0, 'Favorites'),
                      (1, 'History'),
                      (2, 'Downloads'),
                    ],
                    onChanged: (v) => setState(() => _tab = v),
                  ),
                ),
              ),
            ),
            if (empty)
              SliverFillRemaining(hasScrollBody: false, child: _empty())
            else ...[
              if (_tab == 2 && active.isNotEmpty)
                SliverList(
                  delegate: SliverChildListDelegate([
                    for (final t in active)
                      ListTile(
                        onTap: t.failed
                            ? () => Downloads.instance.download(t.video)
                            : null,
                        contentPadding: EdgeInsets.symmetric(horizontal: m),
                        leading: Icon(
                          t.failed
                              ? CupertinoIcons.exclamationmark_circle
                              : CupertinoIcons.arrow_down_circle,
                          color: N.red,
                        ),
                        title: Text(
                          t.video.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: N.label,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: t.failed
                              ? Text('Download failed — tap to retry',
                                  style: N.caption)
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    value: t.progress > 0 ? t.progress : null,
                                    minHeight: 3,
                                    color: N.red,
                                    backgroundColor: N.fill,
                                  ),
                                ),
                        ),
                      ),
                  ]),
                ),
              SliverVideoGrid(
                videos: _tab == 2 ? store.downloads : list,
                top: 4,
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _empty() {
    switch (_tab) {
      case 0:
        return const Empty(
          icon: CupertinoIcons.heart,
          title: 'No Favorites',
          hint: 'Tap the heart on a video to add it here.',
        );
      case 1:
        return const Empty(
          icon: CupertinoIcons.clock,
          title: 'Nothing Watched Yet',
          hint: 'Videos you open will show up here.',
        );
      default:
        return const Empty(
          icon: CupertinoIcons.arrow_down_circle,
          title: 'No Downloads',
          hint: 'Use Download on a video page.',
        );
    }
  }
}
