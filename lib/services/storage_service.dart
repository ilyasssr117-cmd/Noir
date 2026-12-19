import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/video_item.dart';

class StorageService extends ChangeNotifier {
  static final StorageService instance = StorageService._();
  StorageService._();
  SharedPreferences? _p;
  List<VideoItem> favorites = [];
  List<VideoItem> history = [];
  List<String> searches = [];
  bool autoplay = true;
  bool blurThumbs = false;
  String quality = 'auto';

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    favorites = _load('favorites');
    history = _load('history');
    searches = _p!.getStringList('searches') ?? [];
    autoplay = _p!.getBool('autoplay') ?? true;
    blurThumbs = _p!.getBool('blur') ?? false;
    quality = _p!.getString('quality') ?? 'auto';
    notifyListeners();
  }

  List<VideoItem> _load(String k) {
    try {
      return (jsonDecode(_p!.getString(k) ?? '[]') as List)
          .map((e) => VideoItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _save() async {
    await _p!.setString('favorites', jsonEncode(favorites.map((e) => e.toJson()).toList()));
    await _p!.setString('history', jsonEncode(history.map((e) => e.toJson()).toList()));
    await _p!.setStringList('searches', searches);
    await _p!.setBool('autoplay', autoplay);
    await _p!.setBool('blur', blurThumbs);
    await _p!.setString('quality', quality);
    notifyListeners();
  }

  bool isFav(VideoItem v) => favorites.any((e) => e.key == v.key);
  void toggleFav(VideoItem v) {
    if (isFav(v)) {
      favorites.removeWhere((e) => e.key == v.key);
    } else {
      favorites.insert(0, v);
    }
    _save();
  }

  void addHistory(VideoItem v) {
    history.removeWhere((e) => e.key == v.key);
    history.insert(0, v);
    if (history.length > 100) history = history.take(100).toList();
    _save();
  }

  void addSearch(String q) {
    if (q.trim().isEmpty) return;
    searches.remove(q);
    searches.insert(0, q);
    if (searches.length > 20) searches = searches.take(20).toList();
    _save();
  }

  void setAutoplay(bool v) { autoplay = v; _save(); }
  void setBlur(bool v) { blurThumbs = v; _save(); }
  void setQuality(String v) { quality = v; _save(); }
  Future<void> clearAll() async {
    favorites = []; history = []; searches = [];
    await _save();
  }
}
