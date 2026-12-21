import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'net.dart';
import 'store.dart';
import 'streams.dart';

/// Explicit download lifecycle.
///
/// downloading -> paused    (pause: stream stopped, .part kept)
/// paused      -> downloading (resume: fresh URL + Range request)
/// downloading -> failed    (network/HTTP error: .part kept for retry)
/// failed      -> downloading (retry resumes from the .part size)
/// downloading/paused/failed -> cancelled (.part deleted, task removed)
/// downloading -> done      (.part renamed to the final file)
enum DownloadState { downloading, paused, failed, done, cancelled }

class DownloadTask {
  DownloadTask(this.video);

  final VideoItem video;
  DownloadState state = DownloadState.downloading;

  /// Bytes safely on disk in the .part file (or the final file when done).
  int receivedBytes = 0;

  /// Full size when the server told us; 0 = unknown.
  int totalBytes = 0;

  /// Honest note about the last attempt, e.g. the server ignored the
  /// Range request and the download restarted from the beginning.
  String? notice;

  /// Short failure reason when [state] is [DownloadState.failed].
  String? error;

  /// Smoothed download speed, bytes/sec (0 when not downloading).
  double bytesPerSecond = 0;

  int get percent => (progress * 100).floor();

  /// Estimated seconds left at the current speed, null if unknown.
  int? get etaSeconds {
    if (state != DownloadState.downloading ||
        bytesPerSecond <= 0 ||
        totalBytes <= receivedBytes) {
      return null;
    }
    return ((totalBytes - receivedBytes) / bytesPerSecond).ceil();
  }

  String get speedLabel => bytesPerSecond <= 0
      ? ''
      : '${DownloadEngine.formatBytes(bytesPerSecond.round())}/s';

  /// True between a pause/cancel tap and the stream actually stopping.
  /// Guards the buttons against double-tap races during cleanup.
  bool stopping = false;

  double get progress {
    if (state == DownloadState.done) return 1;
    if (totalBytes <= 0) return 0;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  bool get done => state == DownloadState.done;
  bool get failed => state == DownloadState.failed;
  bool get paused => state == DownloadState.paused;
  bool get isActive =>
      state == DownloadState.downloading ||
      state == DownloadState.paused ||
      state == DownloadState.failed;
}

/// A resolved, directly downloadable URL plus the headers it needs
/// (Referer above all). Produced fresh on every resume: stream tokens
/// expire, so a paused download must never reuse a stale URL.
class DownloadTarget {
  const DownloadTarget(this.url, [this.headers = const {}]);
  final String url;
  final Map<String, String> headers;
}

typedef DownloadDirectoryProvider = Future<Directory> Function();

/// [fresh] is true when resuming/retrying (or a .part from an earlier
/// launch exists): the resolver must bypass any cached stream URL.
typedef DownloadUrlResolver = Future<DownloadTarget> Function(
  VideoItem video, {
  required bool fresh,
});

enum _StopKind { pause, cancel }

class _Stopped implements Exception {
  const _Stopped();
}

/// Bookkeeping for one in-flight attempt. The attempt future owns the
/// subscription, sink and client; pause/cancel only signal it, so
/// cleanup happens in exactly one place.
class _Run {
  Future<void> future = Future<void>.value();
  _StopKind? stopKind;
  http.Client? client;
  StreamSubscription<List<int>>? subscription;
  Completer<void>? pumpDone;

  bool get stopRequested => stopKind != null;

  void requestStop(_StopKind kind) {
    // Cancel wins over an in-progress pause; a second pause is a no-op.
    if (stopKind == _StopKind.cancel) return;
    if (stopKind == kind) return;
    stopKind = kind;
    final sub = subscription;
    subscription = null;
    sub?.cancel();
    // Closing the client aborts a pending send() and the socket under
    // the response stream, so pause does not wait on the network.
    client?.close();
    final done = pumpDone;
    if (done != null && !done.isCompleted) {
      done.completeError(const _Stopped());
    }
  }
}

/// Download core with injectable storage directory and URL resolver, so
/// the whole state machine is unit-testable against a local HttpServer
/// without path_provider or stream extraction. [Downloads] is the app
/// singleton wired to the real directory, resolver, Store and the
/// Live Activity channel.
class DownloadEngine extends ChangeNotifier {
  DownloadEngine({
    required DownloadDirectoryProvider directory,
    required DownloadUrlResolver resolve,
    http.Client Function()? clientFactory,
    this.headerTimeout = const Duration(seconds: 20),
    this.idleTimeout = const Duration(seconds: 30),
  })  : _directory = directory,
        _resolve = resolve,
        _clientFactory = clientFactory ?? http.Client.new;

  /// Response-header and body-inactivity limits (injectable for tests).
  final Duration headerTimeout;
  final Duration idleTimeout;

  final DownloadDirectoryProvider _directory;
  final DownloadUrlResolver _resolve;
  final http.Client Function() _clientFactory;

  final List<DownloadTask> tasks = [];
  final Map<String, _Run> _runs = {};

  /// In-flight .part cleanup per video key. A new download for the
  /// same video waits for it, so an old cancel can never delete the
  /// partial file a newer attempt just started writing.
  final Map<String, Future<void>> _cleanup = {};
  final Set<String> _deleting = {};
  final Map<String, Future<int?>> _sizeFutures = {};
  final Map<String, int?> _sizeValues = {};
  bool _disposed = false;

  /// Stable file name across launches (String.hashCode is not guaranteed
  /// to be), so a downloaded video can be found and played offline.
  static String fileNameFor(VideoItem video) {
    var h = 0x811c9dc5;
    for (final c in video.key.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return 'noir_${h.toRadixString(16)}.mp4';
  }

  /// "512 B" / "840 KB" / "12.4 MB" / "1.2 GB" (binary units).
  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var value = bytes / 1024;
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final text = unit == 0
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    return '$text ${units[unit]}';
  }

  DownloadTask? taskFor(VideoItem video) {
    for (final t in tasks) {
      if (t.video.key == video.key) return t;
    }
    return null;
  }

  Future<File> _finalFile(VideoItem video) async {
    final dir = await _directory();
    return File('${dir.path}/${fileNameFor(video)}');
  }

  Future<File> _partFile(VideoItem video) async {
    final dir = await _directory();
    return File('${dir.path}/${fileNameFor(video)}.part');
  }

  /// The completed file on disk, or null. Used for offline playback.
  Future<File?> localFile(VideoItem video) async {
    try {
      final f = await _finalFile(video);
      if (await f.exists() && await f.length() > 0) return f;
    } catch (_) {}
    return null;
  }

  /// Actual size of the completed file, read once and cached (the file
  /// only changes through this engine, which invalidates the cache).
  /// Null when the file is missing.
  Future<int?> completedSize(VideoItem video) {
    return _sizeFutures.putIfAbsent(video.key, () async {
      int? size;
      try {
        final f = await _finalFile(video);
        if (await f.exists()) size = await f.length();
      } catch (_) {}
      _sizeValues[video.key] = size;
      return size;
    });
  }

  /// Synchronous peek at a previously read size, for first paint.
  int? peekCompletedSize(VideoItem video) => _sizeValues[video.key];

  void _invalidateSize(VideoItem video) {
    _sizeFutures.remove(video.key);
    _sizeValues.remove(video.key);
  }

  /// Hook: state transition or whole-percent progress change.
  /// The app singleton drives the Live Activity (and Store) from here.
  void taskUpdated(DownloadTask task) {}

  /// Hook: a completed download was deleted from disk.
  void completedDeleted(VideoItem video) {}

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _transition(DownloadTask task, DownloadState state) {
    task.state = state;
    task.stopping = false;
    taskUpdated(task);
    _notify();
  }

  /// Start a download, or resume/retry the existing task for this video.
  /// Double-taps while downloading return the in-flight attempt instead
  /// of starting a second one. The returned future completes when the
  /// attempt ends (done, paused, failed or cancelled); it never throws.
  Future<void> download(VideoItem video) {
    final cleanup = _cleanup[video.key];
    if (cleanup != null) {
      return cleanup.then((_) => download(video));
    }
    final existing = taskFor(video);
    if (existing != null) {
      switch (existing.state) {
        case DownloadState.downloading:
          return _runs[video.key]?.future ?? Future<void>.value();
        case DownloadState.paused:
        case DownloadState.failed:
          return resume(existing);
        case DownloadState.done:
          // Marked done but the file vanished (deleted outside the app):
          // download it again instead of pretending it is still there.
          return () async {
            if (await localFile(video) != null) return;
            tasks.remove(existing);
            _invalidateSize(video);
            await download(video);
          }();
        case DownloadState.cancelled:
          tasks.remove(existing);
      }
    }
    final task = DownloadTask(video);
    tasks.insert(0, task);
    return _launch(task, fresh: false);
  }

  /// Resume a paused download or retry a failed one. The stream URL is
  /// re-resolved fresh and the request carries `Range: bytes=<part>-`.
  Future<void> resume(DownloadTask task) {
    if (task.state == DownloadState.downloading) {
      return _runs[task.video.key]?.future ?? Future<void>.value();
    }
    if (task.state != DownloadState.paused &&
        task.state != DownloadState.failed) {
      return Future<void>.value();
    }
    return _launch(task, fresh: true);
  }

  /// Stop reading the stream, keep the .part file and the progress.
  /// Completes once the sink is flushed and the state is paused.
  Future<void> pause(DownloadTask task) async {
    if (task.state != DownloadState.downloading) return;
    final run = _runs[task.video.key];
    if (run == null) return;
    task.stopping = true;
    _notify();
    run.requestStop(_StopKind.pause);
    await run.future;
  }

  /// Stop (if running), delete the .part file and remove the task.
  /// Works for downloading, paused and failed tasks; a completed
  /// download is removed through [deleteDownload] instead.
  Future<void> cancel(DownloadTask task) async {
    switch (task.state) {
      case DownloadState.done:
      case DownloadState.cancelled:
        return;
      case DownloadState.downloading:
        final run = _runs[task.video.key];
        if (run == null) return;
        task.stopping = true;
        _notify();
        run.requestStop(_StopKind.cancel);
        await run.future;
      case DownloadState.paused:
      case DownloadState.failed:
        // Claim synchronously (racing resume/cancel sees cancelled),
        // but the task stays listed and _cleanup gates any restart
        // until the .part deletion has actually finished.
        task.state = DownloadState.cancelled;
        final cleanup = () async {
          try {
            final part = await _partFile(task.video);
            if (await part.exists()) await part.delete();
          } catch (_) {}
        }();
        _cleanup[task.video.key] = cleanup;
        try {
          await cleanup;
        } finally {
          if (identical(_cleanup[task.video.key], cleanup)) {
            _cleanup.remove(task.video.key);
          }
        }
        tasks.remove(task);
        task.receivedBytes = 0;
        taskUpdated(task);
        _notify();
    }
  }

  /// Delete a completed download: file from disk, task (if any) and,
  /// via [completedDeleted], the persisted Store entry. Returns false
  /// when an active/paused/failed task owns the video (cancel it
  /// first) or a delete is already in flight.
  Future<bool> deleteDownload(VideoItem video) async {
    if (!_deleting.add(video.key)) return false;
    try {
      final task = taskFor(video);
      if (task != null && task.isActive) return false;
      final file = await _finalFile(video);
      if (await file.exists()) await file.delete();
      final part = await _partFile(video);
      if (await part.exists()) await part.delete();
      if (task != null) tasks.remove(task);
      _invalidateSize(video);
      completedDeleted(video);
      _notify();
      return true;
    } catch (_) {
      return false;
    } finally {
      _deleting.remove(video.key);
    }
  }

  Future<void> _launch(DownloadTask task, {required bool fresh}) {
    final run = _Run();
    _runs[task.video.key] = run;
    task.error = null;
    _invalidateSize(task.video);
    _transition(task, DownloadState.downloading);
    run.future = _attempt(task, run, fresh: fresh).whenComplete(() {
      if (identical(_runs[task.video.key], run)) {
        _runs.remove(task.video.key);
      }
    });
    return run.future;
  }

  /// One attempt, including internal restarts when the server refuses
  /// to resume. Never throws: every outcome lands in the state machine.
  Future<void> _attempt(
    DownloadTask task,
    _Run run, {
    required bool fresh,
  }) async {
    final video = task.video;
    IOSink? sink;
    http.Client? client;

    Future<void> closeSink() async {
      final s = sink;
      sink = null;
      if (s == null) return;
      try {
        await s.flush();
      } catch (_) {}
      try {
        await s.close();
      } catch (_) {}
    }

    Future<int> partLength() async {
      try {
        final part = await _partFile(video);
        if (await part.exists()) return await part.length();
      } catch (_) {}
      return 0;
    }

    try {
      final file = await _finalFile(video);
      final part = await _partFile(video);
      var restarts = 0;

      while (true) {
        var partSize = await partLength();
        task.receivedBytes = partSize;
        if (task.totalBytes < partSize) task.totalBytes = 0;

        // Fresh URL whenever resuming: tokens in stream URLs expire.
        final target = await _resolve(
          video,
          fresh: fresh || partSize > 0 || restarts > 0,
        );
        if (target.url.isEmpty) {
          throw StateError('No downloadable stream found');
        }
        if (run.stopRequested) throw const _Stopped();

        client = _clientFactory();
        run.client = client;
        final req = http.Request('GET', Uri.parse(target.url));
        req.headers.addAll(target.headers);
        if (partSize > 0) req.headers['Range'] = 'bytes=$partSize-';
        final resp = await client
            .send(req)
            .timeout(headerTimeout);
        if (run.stopRequested) {
          await _discard(resp);
          throw const _Stopped();
        }

        if (resp.statusCode == 416 && partSize > 0) {
          // Range not satisfiable: the .part is at/past the end.
          final total = _rangeTotal(resp.headers['content-range']);
          await _discard(resp);
          client.close();
          client = null;
          run.client = null;
          if (total != null && partSize == total) {
            // Already complete; only the rename was missing.
            task.receivedBytes = partSize;
            task.totalBytes = total;
            await _finalize(task, part, file);
            return;
          }
          if (++restarts > 2) throw StateError('HTTP 416');
          task.notice = 'Server could not resume — restarted';
          await _truncate(part);
          continue;
        }

        if (resp.statusCode != 200 && resp.statusCode != 206) {
          await _discard(resp);
          throw StateError('HTTP ${resp.statusCode}');
        }

        var append = false;
        if (resp.statusCode == 206) {
          final range = _parseContentRange(resp.headers['content-range']);
          final contentLength = resp.contentLength ?? 0;
          if (range == null || range.start != partSize) {
            // Appending at the wrong offset would corrupt the file.
            await _discard(resp);
            client.close();
            client = null;
            run.client = null;
            if (++restarts > 2) {
              throw StateError('Server sent an unexpected range');
            }
            task.notice = 'Server sent an unexpected range — restarted';
            await _truncate(part);
            continue;
          }
          append = partSize > 0;
          task.totalBytes =
              range.total ?? (contentLength > 0 ? partSize + contentLength : 0);
        } else {
          // 200: full body. With a .part on disk the server ignored the
          // Range request — restart honestly from zero, never append.
          if (partSize > 0) {
            task.notice = 'Server ignored resume — restarted';
          }
          task.totalBytes = resp.contentLength ?? 0;
          partSize = 0;
        }
        task.receivedBytes = partSize;

        sink = part.openWrite(
          mode: append ? FileMode.append : FileMode.write,
        );
        var lastPercent = -1;
        var lastNotifyBytes = task.receivedBytes;
        var speedBytes = 0;
        var speedAt = DateTime.now();
        task.bytesPerSecond = 0;
        await _pump(resp.stream, sink!, run, (chunkLength) {
          task.receivedBytes += chunkLength;
          speedBytes += chunkLength;
          final now = DateTime.now();
          final dt = now.difference(speedAt).inMilliseconds;
          if (dt >= 500) {
            final instant = speedBytes * 1000 / dt;
            task.bytesPerSecond = task.bytesPerSecond == 0
                ? instant
                : task.bytesPerSecond * 0.6 + instant * 0.4;
            speedBytes = 0;
            speedAt = now;
          }
          final percent = task.percent;
          final grew = task.receivedBytes - lastNotifyBytes;
          if (percent != lastPercent || grew >= 256 * 1024) {
            lastPercent = percent;
            lastNotifyBytes = task.receivedBytes;
            taskUpdated(task);
            _notify();
          }
        });
        task.bytesPerSecond = 0;
        await closeSink();
        if (run.stopRequested) throw const _Stopped();

        if (task.totalBytes > 0 && task.receivedBytes < task.totalBytes) {
          // Clean EOF short of the promised size: keep the .part so a
          // retry resumes instead of starting over.
          throw StateError('Connection ended early');
        }
        if (task.receivedBytes == 0) {
          throw StateError('Empty download');
        }
        await _finalize(task, part, file);
        return;
      }
    } on _Stopped {
      await closeSink();
      if (run.stopKind == _StopKind.cancel) {
        task.state = DownloadState.cancelled;
        final cleanup = () async {
          try {
            final part = await _partFile(video);
            if (await part.exists()) await part.delete();
          } catch (_) {}
        }();
        _cleanup[video.key] = cleanup;
        try {
          await cleanup;
        } finally {
          if (identical(_cleanup[video.key], cleanup)) {
            _cleanup.remove(video.key);
          }
        }
        tasks.remove(task);
        task.receivedBytes = 0;
        task.stopping = false;
        taskUpdated(task);
        _notify();
      } else {
        task.receivedBytes = await partLength();
        _transition(task, DownloadState.paused);
      }
    } catch (e) {
      await closeSink();
      if (run.stopRequested) {
        // The stop aborted the request/stream; that is not a failure.
        if (run.stopKind == _StopKind.cancel) {
          task.state = DownloadState.cancelled;
          final cleanup = () async {
            try {
              final part = await _partFile(video);
              if (await part.exists()) await part.delete();
            } catch (_) {}
          }();
          _cleanup[video.key] = cleanup;
          try {
            await cleanup;
          } finally {
            if (identical(_cleanup[video.key], cleanup)) {
              _cleanup.remove(video.key);
            }
          }
          tasks.remove(task);
          task.receivedBytes = 0;
          task.stopping = false;
          taskUpdated(task);
          _notify();
        } else {
          task.receivedBytes = await partLength();
          _transition(task, DownloadState.paused);
        }
      } else {
        task.receivedBytes = await partLength();
        task.error = _describe(e);
        _transition(task, DownloadState.failed);
      }
    } finally {
      await closeSink();
      client?.close();
      run.client = null;
      run.subscription = null;
      run.pumpDone = null;
      task.stopping = false;
    }
  }

  /// Stream the body into [sink] under a subscription the run can
  /// cancel. Chunks already handed to the sink are flushed by the
  /// caller's close, so pausing never loses received bytes.
  Future<void> _pump(
    Stream<List<int>> stream,
    IOSink sink,
    _Run run,
    void Function(int chunkLength) onChunk,
  ) {
    final done = Completer<void>();
    run.pumpDone = done;
    // Idle timeout: a server that accepts then goes silent must not
    // pin the task in Downloading forever. On timeout the attempt
    // fails with the .part kept, so Retry resumes.
    Timer? idle;
    void armIdle() {
      idle?.cancel();
      idle = Timer(idleTimeout, () {
        if (!done.isCompleted) {
          done.completeError(TimeoutException('Download stalled', idleTimeout));
        }
      });
    }

    armIdle();
    run.subscription = stream.listen(
      (chunk) {
        if (done.isCompleted) return;
        armIdle();
        sink.add(chunk);
        onChunk(chunk.length);
      },
      onError: (Object e, StackTrace s) {
        if (!done.isCompleted) done.completeError(e, s);
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    return done.future.whenComplete(() {
      idle?.cancel();
      run.subscription = null;
      run.pumpDone = null;
    });
  }

  Future<void> _discard(http.StreamedResponse resp) async {
    final sub = resp.stream.listen(null, onError: (_) {});
    await sub.cancel();
  }

  Future<void> _truncate(File part) async {
    try {
      await part.writeAsBytes(const [], flush: true);
    } catch (_) {}
  }

  Future<void> _finalize(DownloadTask task, File part, File file) async {
    if (await file.exists()) await file.delete();
    await part.rename(file.path);
    if (task.totalBytes <= 0) task.totalBytes = task.receivedBytes;
    task.error = null;
    _sizeValues[task.video.key] = task.receivedBytes;
    _sizeFutures[task.video.key] = Future<int?>.value(task.receivedBytes);
    _transition(task, DownloadState.done);
  }

  /// `bytes 100-199/500` -> (start: 100, total: 500); total is null for
  /// the `bytes 100-199/*` form. Null when unparseable.
  ({int start, int? total})? _parseContentRange(String? header) {
    if (header == null) return null;
    final m = RegExp(r'bytes\s+(\d+)-(\d+)/(\d+|\*)').firstMatch(header);
    if (m == null) return null;
    final total = m.group(3);
    return (
      start: int.parse(m.group(1)!),
      total: total == '*' ? null : int.parse(total!),
    );
  }

  /// `bytes */500` (416) -> 500.
  int? _rangeTotal(String? header) {
    if (header == null) return null;
    final m = RegExp(r'bytes\s+\*/(\d+)').firstMatch(header);
    return m == null ? null : int.parse(m.group(1)!);
  }

  String _describe(Object e) {
    if (e is StateError) return e.message;
    if (e is SocketException || e is http.ClientException) {
      return 'Network error';
    }
    if (e is TimeoutException) return 'Timed out';
    return 'Download failed';
  }

  @override
  void dispose() {
    _disposed = true;
    for (final run in _runs.values) {
      run.requestStop(_StopKind.cancel);
    }
    super.dispose();
  }
}

/// The app-wide download manager: real documents directory, stream
/// resolution (invalidated on resume so tokens are fresh), Store
/// bookkeeping and the iOS Live Activity.
class Downloads extends DownloadEngine {
  Downloads._()
      : super(
          directory: getApplicationDocumentsDirectory,
          resolve: _resolveTarget,
        );

  static final Downloads instance = Downloads._();

  // Native side: AppDelegate handles liveUpdate/liveEnd on flow/native.
  static const _live = MethodChannel('flow/native');

  static String fileNameFor(VideoItem video) =>
      DownloadEngine.fileNameFor(video);

  static Future<DownloadTarget> _resolveTarget(
    VideoItem video, {
    required bool fresh,
  }) async {
    if (fresh) Streams.invalidate(video.url);
    final res = await Streams.resolve(
      video.url,
      expectedSeconds: video.seconds,
    );
    // Progressive mp4 only: downloading an HLS playlist would save a
    // text file, not the video. HLS-only sources fail honestly.
    final cand = res.candidates
        .where((c) =>
            !c.hls &&
            (c.progressive || c.url.toLowerCase().contains('.mp4')))
        .firstOrNull;
    if (cand == null) {
      throw StateError(
        res.candidates.isEmpty
            ? 'No downloadable stream found'
            : 'This video is streaming-only (HLS)',
      );
    }
    return DownloadTarget(
      cand.url,
      headers(cand.referer.isEmpty ? video.url : cand.referer,
          forUrl: cand.url, sessionCookies: true),
    );
  }

  @override
  void taskUpdated(DownloadTask task) {
    if (task.state == DownloadState.done) {
      Store.instance.addDownload(task.video);
    }
    final downloading =
        tasks.where((t) => t.state == DownloadState.downloading).toList();
    final liveCount = tasks
        .where((t) =>
            t.state == DownloadState.downloading ||
            t.state == DownloadState.paused)
        .length;
    switch (task.state) {
      case DownloadState.downloading:
      case DownloadState.paused:
        // Pause keeps the activity up at the paused progress; resume
        // picks it back up from there.
        _liveUpdate(task, liveCount);
      case DownloadState.done:
      case DownloadState.failed:
      case DownloadState.cancelled:
        if (downloading.isNotEmpty) {
          _liveUpdate(downloading.first, liveCount);
        } else {
          _live.invokeMethod('liveEnd', {
            'title': task.video.title,
            'finished': task.state == DownloadState.done,
          }).catchError((_) => null);
        }
    }
  }

  void _liveUpdate(DownloadTask task, int count) {
    _live.invokeMethod('liveUpdate', {
      'title': task.video.title,
      'progress': task.progress,
      'count': count < 1 ? 1 : count,
    }).catchError((_) => null);
  }

  @override
  void completedDeleted(VideoItem video) {
    Store.instance.removeDownload(video);
  }
}
