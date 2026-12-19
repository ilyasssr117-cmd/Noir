import 'package:flutter/foundation.dart';
import '../models/video_item.dart';

/// Global mini-player state (idea parity with reference mini player).
class MiniPlayerService extends ChangeNotifier {
  static final MiniPlayerService instance = MiniPlayerService._();
  MiniPlayerService._();
  VideoItem? video;
  String? streamUrl;
  bool playing = false;
  void show(VideoItem v, String stream) {
    video = v; streamUrl = stream; playing = true; notifyListeners();
  }
  void toggle() { playing = !playing; notifyListeners(); }
  void close() { video = null; streamUrl = null; playing = false; notifyListeners(); }
}
