import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'net.dart';
import 'store.dart';
import 'streams.dart';

class DownloadTask {
  DownloadTask(this.video);
  final VideoItem video;
  double progress = 0;
  bool done = false;
  bool failed = false;
}

class Downloads extends ChangeNotifier {
  static final Downloads instance = Downloads._();
  Downloads._();
  static const _live = MethodChannel('noir/download_activity');
  final List<DownloadTask> tasks = [];

  Future<void> download(VideoItem video) async {
    if (tasks.any((t) => t.video.key == video.key && !t.done && !t.failed))
      return;
    final task = DownloadTask(video);
    tasks.insert(0, task);
    notifyListeners();
    try {
      final res = await Streams.resolve(
        video.url,
        expectedSeconds: video.seconds,
      );
      final stream = res.candidates
          .firstWhere(
            (c) => c.url.contains('.mp4'),
            orElse: () => res.candidates.isEmpty
                ? const StreamCandidate('', '', '', 9)
                : res.candidates.first,
          )
          .url;
      if (stream.isEmpty) throw StateError('no stream');
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/noir_${video.key.hashCode.abs()}.mp4');
      final req = http.Request('GET', Uri.parse(stream));
      req.headers.addAll(headers(video.url)); // Referer always
      final resp = await req.send();
      if (resp.statusCode != 200 && resp.statusCode != 206) {
        throw StateError('HTTP ${resp.statusCode}');
      }
      final total = resp.contentLength ?? 0;
      var received = 0;
      var lastNotify = 0;
      final sink = file.openWrite();
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          task.progress = received / total;
          final pct = (task.progress * 100).floor();
          if (pct != lastNotify) {
            lastNotify = pct;
            notifyListeners();
            _liveActivity(video.title, task.progress);
          }
        }
      }
      await sink.close();
      task.done = true;
      task.progress = 1;
      Store.instance.addDownload(video);
    } catch (_) {
      task.failed = true;
    }
    notifyListeners();
    _liveActivity(video.title, task.done ? 1 : 0, end: true);
  }

  void _liveActivity(String title, double progress, {bool end = false}) {
    _live
        .invokeMethod('update', {
          'title': title,
          'progress': progress,
          'end': end,
        })
        .catchError((_) => null);
  }
}
