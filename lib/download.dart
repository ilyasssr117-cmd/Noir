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

  Future<File?> localFile(VideoItem video) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/${fileNameFor(video)}');
      if (await f.exists() && await f.length() > 0) return f;
    } catch (_) {}
    return null;
  }

  Future<void> download(VideoItem video) async {
    if (tasks.any((t) => t.video.key == video.key && !t.done && !t.failed))
      return;
    tasks.removeWhere((t) => t.video.key == video.key && t.failed);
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
      final file = File('${dir.path}/${fileNameFor(video)}');
      final part = File('${file.path}.part');
      final req = http.Request('GET', Uri.parse(stream));
      req.headers.addAll(headers(video.url)); // Referer always
      final resp = await req.send();
      if (resp.statusCode != 200 && resp.statusCode != 206) {
        throw StateError('HTTP ${resp.statusCode}');
      }
      final total = resp.contentLength ?? 0;
      var received = 0;
      var lastNotify = 0;
      final sink = part.openWrite();
      try {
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
      } finally {
        await sink.close();
      }
      await part.rename(file.path);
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
    _live.invokeMethod('update', {
      'title': title,
      'progress': progress,
      'end': end,
    }).catchError((_) => null);
  }
}
