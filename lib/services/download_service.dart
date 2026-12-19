import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../models/video_item.dart';
import 'http_client.dart';
import 'storage_service.dart';
import 'stream_extractor.dart';

class DownloadTask {
  DownloadTask(this.video);
  final VideoItem video;
  double progress = 0;
  bool done = false;
  bool failed = false;
  String? path;
}

/// Downloads resolved mp4 streams to app documents, always with Referer,
/// mirroring progress to the iOS Live Activity (DownloadActivity) when present.
class DownloadService extends ChangeNotifier {
  static final DownloadService instance = DownloadService._();
  DownloadService._();
  static const _live = MethodChannel('noir/download_activity');
  final List<DownloadTask> tasks = [];

  Future<void> download(VideoItem video) async {
    if (tasks.any((t) => t.video.key == video.key && !t.done && !t.failed)) return;
    final task = DownloadTask(video);
    tasks.insert(0, task);
    notifyListeners();
    try {
      final res = await StreamExtractor.resolve(video.url);
      final stream = res.streams.firstWhere((s) => s.contains('.mp4'),
          orElse: () => res.streams.isEmpty ? '' : res.streams.first);
      if (stream.isEmpty) throw StateError('No downloadable stream');
      final dir = await getApplicationDocumentsDirectory();
      final safe = video.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final file = File('${dir.path}/noir_${safe.hashCode.abs()}.mp4');
      final req = http.Request('GET', Uri.parse(stream));
      req.headers.addAll(noirHeaders(video.url));
      final resp = await req.send();
      if (resp.statusCode != 200 && resp.statusCode != 206) {
        throw StateError('HTTP ${resp.statusCode}');
      }
      final total = resp.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          task.progress = received / total;
          notifyListeners();
          _liveActivity(video.title, task.progress);
        }
      }
      await sink.close();
      task.done = true;
      task.progress = 1;
      task.path = file.path;
      StorageService.instance.addDownload(video);
      StorageService.instance.notify('Download finished: ${video.title}');
    } catch (_) {
      task.failed = true;
    }
    notifyListeners();
    _liveActivity(video.title, task.done ? 1 : 0, end: true);
  }

  void _liveActivity(String title, double progress, {bool end = false}) {
    _live.invokeMethod('update', {'title': title, 'progress': progress, 'end': end})
        .catchError((_) => null);
  }
}
