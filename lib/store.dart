import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class Store extends ChangeNotifier {
  static final Store instance = Store._();
  Store._();
  SharedPreferences? _p;

  List<VideoItem> favorites = [];
  List<VideoItem> history = [];
  List<VideoItem> downloads = [];
  List<String> searches = [];
  Set<String> _favKeys = {};
  Map<String, double> progress = {};
  bool ageConfirmed = false;
  bool autoplay = true;
  bool autoplayNext = true;
  bool haptics = true;
  String themeMode = 'dark'; // dark | light | system
  String quality = 'auto'; // auto | high | low
  double speed = 1.0;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    favorites = _load('favorites');
    _favKeys = favorites.map((e) => e.key).toSet();
    history = _load('history');
    downloads = _load('downloads');
    searches = _p!.getStringList('searches') ?? [];
    ageConfirmed = _p!.getBool('ageConfirmed') ?? false;
    autoplay = _p!.getBool('autoplay') ?? true;
    autoplayNext = _p!.getBool('autoplayNext') ?? true;
    haptics = _p!.getBool('haptics') ?? true;
    themeMode = _p!.getString('themeMode') ?? 'dark';
    quality = _p!.getString('quality') ?? 'auto';
    speed = _p!.getDouble('speed') ?? 1.0;
    try {
      progress = (jsonDecode(_p!.getString('progress') ?? '{}') as Map).map(
        (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
      );
    } catch (_) {}
  }

  List<VideoItem> _load(String k) {
    try {
      return (jsonDecode(_p!.getString(k) ?? '[]') as List)
          .map((e) => VideoItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((v) => v.url.isNotEmpty && v.thumb.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Timer? _saveTimer;

  /// UI updates now; disk writes are coalesced (a burst of taps = one write).
  void _save() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _flush);
  }

  void _flush() {
    final p = _p;
    if (p == null) return;
    p.setString(
      'favorites',
      jsonEncode(favorites.map((e) => e.toJson()).toList()),
    );
    p.setString('history', jsonEncode(history.map((e) => e.toJson()).toList()));
    p.setString(
      'downloads',
      jsonEncode(downloads.map((e) => e.toJson()).toList()),
    );
    p.setStringList('searches', searches);
    p.setString('progress', jsonEncode(progress));
    p.setBool('ageConfirmed', ageConfirmed);
    p.setBool('autoplay', autoplay);
    p.setBool('autoplayNext', autoplayNext);
    p.setBool('haptics', haptics);
    p.setString('themeMode', themeMode);
    p.setString('quality', quality);
    p.setDouble('speed', speed);
  }

  bool isFav(VideoItem v) => _favKeys.contains(v.key);
  void toggleFav(VideoItem v) {
    if (_favKeys.remove(v.key)) {
      favorites.removeWhere((e) => e.key == v.key);
    } else {
      if (v.thumb.trim().isEmpty) return; // no thumbnail -> never stored
      _favKeys.add(v.key);
      favorites.insert(0, v);
    }
    _save();
  }

  /// Delete one favorite (per-item delete in Library).
  void removeFavorite(VideoItem v) {
    if (!_favKeys.remove(v.key)) return;
    favorites.removeWhere((e) => e.key == v.key);
    _save();
  }

  /// Delete one history entry (per-item delete in Library).
  void removeHistory(VideoItem v) {
    final before = history.length;
    history.removeWhere((e) => e.key == v.key);
    if (history.length != before) _save();
  }

  void addHistory(VideoItem v) {
    if (v.thumb.trim().isEmpty) return;
    history.removeWhere((e) => e.key == v.key);
    history.insert(0, v);
    if (history.length > 100) history = history.take(100).toList();
    _save();
  }

  void addDownload(VideoItem v) {
    if (v.thumb.trim().isEmpty) return;
    downloads.removeWhere((e) => e.key == v.key);
    downloads.insert(0, v);
    _save();
  }

  /// Remove a deleted download and persist immediately: the file is
  /// already gone, so killing the app must not resurrect the entry.
  void removeDownload(VideoItem v) {
    final before = downloads.length;
    downloads.removeWhere((e) => e.key == v.key);
    if (downloads.length == before) return;
    _save();
    _saveTimer?.cancel();
    _flush();
  }

  void addSearch(String q) {
    q = q.trim();
    if (q.isEmpty) return;
    searches.remove(q);
    searches.insert(0, q);
    if (searches.length > 20) searches = searches.take(20).toList();
    _save();
  }

  double progressOf(VideoItem v) => progress[v.key] ?? 0;
  void setProgress(VideoItem v, double f) {
    if (f <= 0.02 || f >= 0.98) {
      if (progress.remove(v.key) == null) return;
    } else {
      progress[v.key] = f;
      if (progress.length > 300) progress.remove(progress.keys.first);
    }
    _p?.setString(
      'progress',
      jsonEncode(progress),
    ); // no notify: avoid rebuilds
  }

  void setAge() {
    ageConfirmed = true;
    _save();
    _saveTimer?.cancel();
    _flush();
  }

  void setAutoplay(bool v) {
    autoplay = v;
    _save();
  }

  void setAutoplayNext(bool v) {
    autoplayNext = v;
    _save();
  }

  void setHaptics(bool v) {
    haptics = v;
    _save();
  }

  void setThemeMode(String v) {
    themeMode = v;
    _save();
    // Persist now, not after the debounce: killing the app right after
    // switching appearance must not resurrect the old mode.
    _saveTimer?.cancel();
    _flush();
  }

  void setQuality(String v) {
    quality = v;
    _save();
  }

  void setSpeed(double v) {
    speed = v;
    _save();
  }

  void removeSearch(String q) {
    if (searches.remove(q)) _save();
  }

  void clearSearches() {
    searches = [];
    _save();
  }

  void clearHistory() {
    history = [];
    progress = {};
    _save();
  }

  void clearFavorites() {
    favorites = [];
    _favKeys = {};
    _save();
  }
}
