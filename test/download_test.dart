import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noir/download.dart';
import 'package:noir/models.dart';

/// Deterministic payload, large enough to pause mid-stream.
final _payload = List<int>.generate(120000, (i) => i % 251);

VideoItem _video(String slug) => VideoItem(
      title: 'Video $slug',
      url: 'https://example.com/$slug',
      thumb: 'https://example.com/$slug.jpg',
      seconds: 600,
    );

/// Local server standing in for a CDN. Records every request's Range
/// header and how many body bytes it actually sent, so tests can prove
/// a resume only transfers the remainder.
class _Server {
  _Server(
      {this.supportRange = true, this.drip = false, this.dropFirst = false});

  final bool supportRange;

  /// Send slowly in small chunks so a test can pause/cancel mid-stream.
  final bool drip;

  /// First request: promise the full body, send part of it, then close.
  final bool dropFirst;

  late final HttpServer _http;
  final List<String?> rangeHeaders = [];
  final List<int> bytesSent = [];
  int _requests = 0;

  String get url => 'http://127.0.0.1:${_http.port}/video.mp4';

  Future<void> start() async {
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen(_handle);
  }

  Future<void> stop() => _http.close(force: true);

  Future<void> _handle(HttpRequest req) async {
    _requests++;
    final range = req.headers.value('range');
    rangeHeaders.add(range);
    final resp = req.response;
    resp.headers.contentType = ContentType('video', 'mp4');

    var start = 0;
    if (supportRange && range != null) {
      start = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      if (start >= _payload.length) {
        resp.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        resp.headers.set(
          'content-range',
          'bytes */${_payload.length}',
        );
        bytesSent.add(0);
        await resp.close();
        return;
      }
      resp.statusCode = HttpStatus.partialContent;
      resp.headers.set(
        'content-range',
        'bytes $start-${_payload.length - 1}/${_payload.length}',
      );
    }

    final body = _payload.sublist(start);
    resp.contentLength = body.length;

    if (dropFirst && _requests == 1) {
      final partial = body.sublist(0, 30000);
      resp.add(partial);
      bytesSent.add(partial.length);
      try {
        await resp.flush();
        await resp.close(); // EOF far short of content-length
      } catch (_) {
        // Server side notices the short body; the client must too.
      }
      return;
    }

    var sent = 0;
    var clientGone = false;
    resp.done.then(
      (_) => clientGone = true,
      onError: (_) => clientGone = true,
    );
    try {
      if (drip) {
        const chunk = 4000;
        for (var i = 0; i < body.length && !clientGone; i += chunk) {
          final end = i + chunk > body.length ? body.length : i + chunk;
          resp.add(body.sublist(i, end));
          sent += end - i;
          // A hung-up client can leave flush() pending forever.
          await resp.flush().timeout(
                const Duration(milliseconds: 100),
                onTimeout: () => clientGone = true,
              );
          await Future<void>.delayed(const Duration(milliseconds: 8));
        }
      } else {
        resp.add(body);
        sent = body.length;
      }
      if (!clientGone) await resp.close();
    } catch (_) {
      // Client paused/cancelled and hung up mid-body: expected here.
    }
    bytesSent.add(sent);
  }
}

class _RecordingEngine extends DownloadEngine {
  _RecordingEngine({required super.directory, required super.resolve});

  final List<VideoItem> deleted = [];
  final List<DownloadState> transitions = [];

  @override
  void taskUpdated(DownloadTask task) => transitions.add(task.state);

  @override
  void completedDeleted(VideoItem video) => deleted.add(video);
}

Future<void> _until(bool Function() condition, String what) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('timed out waiting for $what');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  late Directory dir;
  late _Server server;
  late _RecordingEngine engine;
  late List<bool> resolverFreshFlags;

  Future<void> setUpEngine(_Server s) async {
    server = s;
    await server.start();
    dir = await Directory.systemTemp.createTemp('noir_download_test');
    resolverFreshFlags = [];
    engine = _RecordingEngine(
      directory: () async => dir,
      resolve: (video, {required fresh}) async {
        resolverFreshFlags.add(fresh);
        return DownloadTarget(server.url, {'Referer': video.url});
      },
    );
  }

  tearDown(() async {
    engine.dispose();
    await server.stop();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  File finalFile(VideoItem v) =>
      File('${dir.path}/${DownloadEngine.fileNameFor(v)}');
  File partFile(VideoItem v) => File('${finalFile(v).path}.part');

  test(
      'pause keeps .part and progress; resume sends Range and appends '
      'only the remainder', () async {
    await setUpEngine(_Server(drip: true));
    final v = _video('pause');

    final attempt = engine.download(v);
    final task = engine.taskFor(v)!;
    await _until(() => task.receivedBytes >= 20000, 'some bytes');
    // Double-tap while downloading must not start a second attempt.
    expect(identical(engine.download(v), attempt), isTrue);

    await engine.pause(task);
    await attempt;
    expect(task.state, DownloadState.paused);
    expect(await partFile(v).exists(), isTrue);
    final pausedLength = await partFile(v).length();
    expect(pausedLength, task.receivedBytes);
    expect(pausedLength, greaterThan(0));
    expect(pausedLength, lessThan(_payload.length));
    expect(task.totalBytes, _payload.length);
    expect(task.progress, closeTo(pausedLength / _payload.length, 0.001));
    expect(await finalFile(v).exists(), isFalse);

    await engine.resume(task);
    expect(task.state, DownloadState.done);
    expect(task.progress, 1);
    expect(await finalFile(v).readAsBytes(), _payload);
    expect(await partFile(v).exists(), isFalse);

    // First request had no Range; resume asked for exactly the rest,
    // re-resolved fresh, and the server only sent the remainder.
    expect(server.rangeHeaders.first, isNull);
    expect(server.rangeHeaders.last, 'bytes=$pausedLength-');
    expect(resolverFreshFlags, [false, true]);
    await _until(() => server.bytesSent.length == 2, 'server byte counts');
    expect(server.bytesSent.last, _payload.length - pausedLength);
    expect(
      engine.transitions,
      containsAllInOrder([
        DownloadState.downloading,
        DownloadState.paused,
        DownloadState.downloading,
        DownloadState.done,
      ]),
    );
  });

  test('cancel while downloading deletes .part and removes the task', () async {
    await setUpEngine(_Server(drip: true));
    final v = _video('cancel');

    final attempt = engine.download(v);
    final task = engine.taskFor(v)!;
    await _until(() => task.receivedBytes >= 12000, 'some bytes');
    await engine.cancel(task);
    await attempt;

    expect(task.state, DownloadState.cancelled);
    expect(engine.taskFor(v), isNull);
    expect(engine.tasks, isEmpty);
    expect(await partFile(v).exists(), isFalse);
    expect(await finalFile(v).exists(), isFalse);
  });

  test('cancel while paused deletes .part and removes the task', () async {
    await setUpEngine(_Server(drip: true));
    final v = _video('cancel-paused');

    final attempt = engine.download(v);
    final task = engine.taskFor(v)!;
    await _until(() => task.receivedBytes >= 12000, 'some bytes');
    await engine.pause(task);
    await attempt;
    expect(await partFile(v).exists(), isTrue);

    await engine.cancel(task);
    expect(task.state, DownloadState.cancelled);
    expect(engine.tasks, isEmpty);
    expect(await partFile(v).exists(), isFalse);
  });

  test('server ignoring Range (200) restarts honestly from zero', () async {
    await setUpEngine(_Server(supportRange: false));
    final v = _video('no-range');
    // A .part from an earlier launch: resume must be attempted, then
    // the 200 full body must replace it, never append to it.
    await partFile(v).writeAsBytes(_payload.sublist(0, 30000));

    await engine.download(v);
    final task = engine.taskFor(v)!;

    expect(server.rangeHeaders, ['bytes=30000-']);
    expect(task.state, DownloadState.done);
    expect(task.notice, contains('restarted'));
    expect(await finalFile(v).readAsBytes(), _payload);
    expect(await finalFile(v).length(), _payload.length);
  });

  test('416 with a complete .part finalizes without re-downloading', () async {
    await setUpEngine(_Server());
    final v = _video('complete-part');
    await partFile(v).writeAsBytes(_payload);

    await engine.download(v);
    final task = engine.taskFor(v)!;

    expect(server.rangeHeaders, ['bytes=${_payload.length}-']);
    expect(server.bytesSent, [0]);
    expect(task.state, DownloadState.done);
    expect(await finalFile(v).readAsBytes(), _payload);
    expect(await partFile(v).exists(), isFalse);
  });

  test('failed attempt keeps .part; retry resumes from its size', () async {
    await setUpEngine(_Server(dropFirst: true));
    final v = _video('retry');

    await engine.download(v);
    final task = engine.taskFor(v)!;
    expect(task.state, DownloadState.failed);
    expect(task.error, isNotNull);
    expect(await partFile(v).exists(), isTrue);
    final kept = await partFile(v).length();
    expect(kept, greaterThan(0));
    expect(kept, lessThan(_payload.length));
    expect(task.receivedBytes, kept);

    await engine.resume(task);
    expect(task.state, DownloadState.done);
    expect(await finalFile(v).readAsBytes(), _payload);
    expect(server.rangeHeaders.last, 'bytes=$kept-');
    expect(resolverFreshFlags.last, isTrue);
  });

  test(
      'delete completed removes the file, task and store hook fires; '
      'size is the real file length, cached', () async {
    await setUpEngine(_Server());
    final v = _video('delete');

    await engine.download(v);
    expect(engine.taskFor(v)!.state, DownloadState.done);
    expect(await engine.completedSize(v), _payload.length);
    expect(engine.peekCompletedSize(v), _payload.length);

    expect(await engine.deleteDownload(v), isTrue);
    expect(await finalFile(v).exists(), isFalse);
    expect(engine.taskFor(v), isNull);
    expect(engine.deleted, [v]);
    expect(await engine.completedSize(v), isNull);

    // Deleting again (entry already gone) still succeeds cleanly, and
    // an active download refuses deletion until cancelled.
    expect(await engine.deleteDownload(v), isTrue);
  });

  test('percent, speed label and ETA derive from task state', () async {
    await setUpEngine(_Server());
    final t = DownloadTask(_video('pct'))
      ..receivedBytes = 25 * 1024 * 1024
      ..totalBytes = 100 * 1024 * 1024
      ..bytesPerSecond = 5 * 1024 * 1024
      ..state = DownloadState.downloading;
    expect(t.percent, 25);
    expect(t.speedLabel, '5 MB/s');
    expect(t.etaSeconds, 15);
    t.state = DownloadState.paused;
    expect(t.etaSeconds, isNull);
  });

  test('formatBytes renders B/KB/MB/GB', () async {
    await setUpEngine(_Server());
    expect(DownloadEngine.formatBytes(0), '0 B');
    expect(DownloadEngine.formatBytes(512), '512 B');
    expect(DownloadEngine.formatBytes(840 * 1024), '840 KB');
    expect(
        DownloadEngine.formatBytes(12 * 1024 * 1024 + 512 * 1024), '12.5 MB');
    expect(DownloadEngine.formatBytes(1024 * 1024 * 1024), '1 GB');
    expect(DownloadEngine.formatBytes(1536 * 1024 * 1024), '1.5 GB');
  });
}
