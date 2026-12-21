import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'buttons.dart';
import 'download.dart';
import 'models.dart';
import 'save.dart';
import 'store.dart';
import 'theme.dart';
import 'watch.dart';
import 'widgets.dart';

class LibraryPage extends StatefulWidget {
  final bool active;

  /// Shell-owned; see HomePage.scrollController.
  final ScrollController? scrollController;
  const LibraryPage({super.key, this.active = true, this.scrollController});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  int _tab = 0; // 0 favorites, 1 history, 2 downloads
  final Set<String> _deleting = {};

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final dl = Downloads.instance;
    final m = context.margin;
    return ListenableBuilder(
      listenable: Listenable.merge([store, dl]),
      builder: (_, __) {
        final active = dl.tasks.where((t) => t.isActive).toList();
        final list = _tab == 0 ? store.favorites : store.history;
        final empty = _tab == 2
            ? active.isEmpty && store.downloads.isEmpty
            : list.isEmpty;
        return CustomScrollView(
          controller: widget.scrollController,
          primary: false,
          physics: scrollPhysics,
          slivers: [
            navBar(context, 'Library'),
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
            else if (_tab == 2)
              SliverPadding(
                padding: EdgeInsets.only(bottom: context.dockInset),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    for (final t in active) _activeRow(t, m),
                    for (final v in store.downloads) _completedRow(v, m),
                  ]),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.only(bottom: context.dockInset),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    for (final v in list) _libraryRow(v, m),
                  ]),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Downloading / paused / failed: status, progress, and 44pt
  /// pause-resume-retry + cancel controls. Tapping a paused or failed
  /// row also resumes it.
  Widget _activeRow(DownloadTask t, double m) {
    final dl = Downloads.instance;
    final percent = (t.progress * 100).floor();
    final size = t.totalBytes > 0
        ? '${DownloadEngine.formatBytes(t.receivedBytes)} of '
              '${DownloadEngine.formatBytes(t.totalBytes)}'
        : DownloadEngine.formatBytes(t.receivedBytes);
    final speed = t.speedLabel.isEmpty ? '' : ' · ${t.speedLabel}';
    final eta = t.etaSeconds == null
        ? ''
        : ' · ${t.etaSeconds! >= 60 ? '${(t.etaSeconds! / 60).ceil()} min left' : '${t.etaSeconds}s left'}';
    final status = switch (t.state) {
      DownloadState.downloading =>
        t.totalBytes > 0
            ? 'Downloading · $percent% · $size$speed$eta'
            : 'Downloading · $size$speed',
      DownloadState.paused =>
        t.totalBytes > 0 ? 'Paused · $percent% · $size' : 'Paused · $size',
      DownloadState.failed =>
        'Failed${t.error == null ? '' : ' · ${t.error}'} · $size kept',
      _ => size,
    };
    final icon = switch (t.state) {
      DownloadState.failed => CupertinoIcons.exclamationmark_circle,
      DownloadState.paused => CupertinoIcons.pause_circle,
      _ => CupertinoIcons.arrow_down_circle,
    };
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: m, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Tap(
              pressedOpacity: 0.7,
              onTap: t.stopping || t.state == DownloadState.downloading
                  ? null
                  : () => dl.resume(t),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 72,
                      height: 42,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          VideoThumb(video: t.video, memWidth: 220),
                          ColoredBox(
                            color: Colors.black.withValues(alpha: 0.35),
                          ),
                          Icon(icon, color: Colors.white, size: 18),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.video.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: N.label,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: N.caption.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (t.notice != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            t.notice!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: N.caption,
                          ),
                        ],
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: t.totalBytes > 0
                                ? t.progress
                                : (t.state == DownloadState.downloading
                                      ? null
                                      : 0),
                            minHeight: 3,
                            color:
                                t.state == DownloadState.paused ||
                                    t.state == DownloadState.failed
                                ? N.faint
                                : N.red,
                            backgroundColor: N.fill,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (t.stopping)
            const SizedBox(
              width: 44,
              height: 44,
              child: Center(child: CupertinoActivityIndicator(radius: 9)),
            )
          else ...[
            Glyph(
              switch (t.state) {
                DownloadState.downloading => CupertinoIcons.pause_fill,
                DownloadState.failed => CupertinoIcons.arrow_clockwise,
                _ => CupertinoIcons.play_fill,
              },
              size: 20,
              color: N.text,
              label: switch (t.state) {
                DownloadState.downloading => 'Pause download',
                DownloadState.failed => 'Retry download',
                _ => 'Resume download',
              },
              onTap: () {
                if (t.state == DownloadState.downloading) {
                  dl.pause(t);
                } else {
                  dl.resume(t);
                }
              },
            ),
            Glyph(
              t.state == DownloadState.failed
                  ? CupertinoIcons.trash
                  : CupertinoIcons.xmark,
              size: 18,
              color: t.state == DownloadState.failed ? N.red : N.sub,
              label: t.state == DownloadState.failed
                  ? 'Delete failed download'
                  : 'Cancel download',
              onTap: () => dl.cancel(t),
            ),
          ],
        ],
      ),
    );
  }

  /// Favorite/history row: tap plays, swipe or trash deletes just
  /// this entry.
  Widget _libraryRow(VideoItem v, double m) {
    final store = Store.instance;
    void delete() {
      if (_tab == 0) {
        store.removeFavorite(v);
      } else {
        store.removeHistory(v);
      }
    }

    return Dismissible(
      key: ValueKey('lib-${v.key}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        color: N.redDark,
        child: const Icon(CupertinoIcons.trash, color: Colors.white, size: 20),
      ),
      onDismissed: (_) => delete(),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: m, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Tap(
                pressedOpacity: 0.7,
                onTap: () => Navigator.of(
                  context,
                ).push(pageRoute(context, (_) => WatchPage(video: v))),
                child: Row(
                  children: [
                    SizedBox(
                      width: 112,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(N.rCard),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              VideoThumb(video: v, memWidth: 336),
                              PositionedDirectional(
                                end: 5,
                                bottom: 5,
                                child: DurationBadge(text: v.duration),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        v.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: N.card,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Glyph(
              CupertinoIcons.trash,
              size: 19,
              color: N.sub,
              label: _tab == 0 ? 'Remove favorite' : 'Remove from history',
              onTap: delete,
            ),
          ],
        ),
      ),
    );
  }

  /// Completed download: tap plays it (from disk), the trash button
  /// deletes it after a confirmation. Size is the real file length,
  /// read once and cached by the download engine.
  Widget _completedRow(VideoItem v, double m) {
    final dl = Downloads.instance;
    final deleting = _deleting.contains(v.key);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: m, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Tap(
              pressedOpacity: 0.7,
              onTap: deleting
                  ? null
                  : () => Navigator.of(
                      context,
                    ).push(pageRoute(context, (_) => WatchPage(video: v))),
              child: Row(
                children: [
                  SizedBox(
                    width: 112,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(N.rCard),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            VideoThumb(video: v, memWidth: 336),
                            PositionedDirectional(
                              end: 5,
                              bottom: 5,
                              child: DurationBadge(text: v.duration),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: N.card,
                        ),
                        const SizedBox(height: 4),
                        FutureBuilder<int?>(
                          future: dl.completedSize(v),
                          initialData: dl.peekCompletedSize(v),
                          builder: (_, snap) {
                            final size = snap.data;
                            final text = size != null
                                ? '${DownloadEngine.formatBytes(size)} · '
                                      '${v.duration}'
                                : snap.connectionState == ConnectionState.done
                                ? 'File missing · ${v.duration}'
                                : v.duration;
                            return Text(text, style: N.caption);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (deleting)
            const SizedBox(
              width: 44,
              height: 44,
              child: Center(child: CupertinoActivityIndicator(radius: 9)),
            )
          else ...[
            Glyph(
              CupertinoIcons.photo_on_rectangle,
              size: 20,
              color: N.text,
              label: 'Save to Photos',
              onTap: () async {
                final f = await dl.localFile(v);
                if (f != null && mounted) {
                  await SaveToPhone.toPhotos(context, f);
                } else if (mounted) {
                  toast(context, 'File missing', aboveDock: true);
                }
              },
            ),
            Glyph(
              CupertinoIcons.share,
              size: 20,
              color: N.text,
              label: 'Share or save to Files',
              onTap: () async {
                final f = await dl.localFile(v);
                if (f != null && mounted) {
                  await SaveToPhone.share(context, f, v.title);
                } else if (mounted) {
                  toast(context, 'File missing', aboveDock: true);
                }
              },
            ),
            Glyph(
              CupertinoIcons.trash,
              size: 20,
              color: N.sub,
              label: 'Delete download',
              onTap: () => _confirmDelete(v),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDelete(VideoItem v) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (c) => CupertinoAlertDialog(
        title: const Text('Delete Download?'),
        content: Text(
          '“${v.title}” will be removed from this device. '
          'You can download it again later.',
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting.add(v.key));
    await Downloads.instance.deleteDownload(v);
    if (mounted) setState(() => _deleting.remove(v.key));
  }

  Widget _empty() {
    switch (_tab) {
      case 0:
        return const Empty(
          icon: CupertinoIcons.heart,
          title: 'No Favorites',
          hint: 'Long-press a video, or use Favorite on its page.',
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
