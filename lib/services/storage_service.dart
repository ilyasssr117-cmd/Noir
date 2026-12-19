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
  String themeMode = 'dark'; // system | dark | light
  bool haptics = true;
  bool previewSound = false;
  bool autoplayNext = true;
  bool fitCover = false; // player: false=contain (no stretch/crop), true=cover
  double speed = 1.0;
  // VXTUBE-idea parity: collections, downloads, creators, reels, progress.
  Map<String, List<VideoItem>> collections = {};
  List<VideoItem> downloads = [];
  List<String> followedCreators = [];
  List<VideoItem> reelFavorites = [];
  Set<String> seenReels = {};
  Map<String, double> progress = {}; // video key -> 0..1
  List<String> notifications = [];
  bool introSeen = false;
  bool ageConfirmed = false;
  bool miniPlayerEnabled = true;
  bool notificationsEnabled = true;
  bool downloadWifiOnly = false;
  String profileName = 'NOIR Member';

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    favorites = _load('favorites');
    history = _load('history');
    searches = _p!.getStringList('searches') ?? [];
    autoplay = _p!.getBool('autoplay') ?? true;
    blurThumbs = _p!.getBool('blur') ?? false;
    quality = _p!.getString('quality') ?? 'auto';
    themeMode = _p!.getString('themeMode') ?? 'dark';
    haptics = _p!.getBool('haptics') ?? true;
    previewSound = _p!.getBool('previewSound') ?? false;
    autoplayNext = _p!.getBool('autoplayNext') ?? true;
    fitCover = _p!.getBool('fitCover') ?? false;
    speed = _p!.getDouble('speed') ?? 1.0;
    downloads = _load('downloads');
    reelFavorites = _load('reelFavorites');
    followedCreators = _p!.getStringList('followedCreators') ?? [];
    seenReels = (_p!.getStringList('seenReels') ?? []).toSet();
    notifications = _p!.getStringList('notifications') ?? [];
    introSeen = _p!.getBool('introSeen') ?? false;
    ageConfirmed = _p!.getBool('ageConfirmed') ?? false;
    miniPlayerEnabled = _p!.getBool('miniPlayer') ?? true;
    notificationsEnabled = _p!.getBool('notificationsEnabled') ?? true;
    downloadWifiOnly = _p!.getBool('downloadWifiOnly') ?? false;
    profileName = _p!.getString('profileName') ?? 'NOIR Member';
    try {
      final raw = jsonDecode(_p!.getString('collections') ?? '{}') as Map;
      collections = raw.map((k, v) => MapEntry(k.toString(),
          (v as List).map((e) => VideoItem.fromJson(Map<String, dynamic>.from(e as Map))).toList()));
      progress = (jsonDecode(_p!.getString('progress') ?? '{}') as Map)
          .map((k, v) => MapEntry(k.toString(), (v as num).toDouble()));
    } catch (_) {}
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
    await _p!.setString('themeMode', themeMode);
    await _p!.setBool('haptics', haptics);
    await _p!.setBool('previewSound', previewSound);
    await _p!.setBool('autoplayNext', autoplayNext);
    await _p!.setBool('fitCover', fitCover);
    await _p!.setDouble('speed', speed);
    await _p!.setString('downloads', jsonEncode(downloads.map((e) => e.toJson()).toList()));
    await _p!.setString('reelFavorites', jsonEncode(reelFavorites.map((e) => e.toJson()).toList()));
    await _p!.setStringList('followedCreators', followedCreators);
    await _p!.setStringList('seenReels', seenReels.toList());
    await _p!.setStringList('notifications', notifications);
    await _p!.setBool('introSeen', introSeen);
    await _p!.setBool('ageConfirmed', ageConfirmed);
    await _p!.setBool('miniPlayer', miniPlayerEnabled);
    await _p!.setBool('notificationsEnabled', notificationsEnabled);
    await _p!.setBool('downloadWifiOnly', downloadWifiOnly);
    await _p!.setString('profileName', profileName);
    await _p!.setString('collections', jsonEncode(collections.map(
        (k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()))));
    await _p!.setString('progress', jsonEncode(progress));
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
  void setThemeMode(String v) { themeMode = v; _save(); }
  void setHaptics(bool v) { haptics = v; _save(); }
  void setPreviewSound(bool v) { previewSound = v; _save(); }
  void setAutoplayNext(bool v) { autoplayNext = v; _save(); }
  void setFitCover(bool v) { fitCover = v; _save(); }
  void setSpeed(double v) { speed = v; _save(); }
  Future<void> clearSearches() async { searches = []; await _save(); }
  Future<void> clearHistory() async { history = []; await _save(); }
  Future<void> clearFavorites() async { favorites = []; await _save(); }
  void createCollection(String name) {
    if (name.trim().isEmpty || collections.containsKey(name.trim())) return;
    collections[name.trim()] = []; _save();
  }
  void deleteCollection(String name) { collections.remove(name); _save(); }
  void toggleInCollection(String name, VideoItem v) {
    final list = collections.putIfAbsent(name, () => []);
    if (list.any((e) => e.key == v.key)) { list.removeWhere((e) => e.key == v.key); }
    else { list.insert(0, v); }
    _save();
  }
  bool inCollection(String name, VideoItem v) =>
      (collections[name] ?? []).any((e) => e.key == v.key);
  void addDownload(VideoItem v) {
    downloads.removeWhere((e) => e.key == v.key); downloads.insert(0, v); _save();
  }
  void removeDownload(VideoItem v) { downloads.removeWhere((e) => e.key == v.key); _save(); }
  bool isFollowing(String name) => followedCreators.contains(name);
  void toggleFollow(String name) {
    if (isFollowing(name)) { followedCreators.remove(name); } else { followedCreators.insert(0, name); }
    _save();
  }
  bool isReelFav(VideoItem v) => reelFavorites.any((e) => e.key == v.key);
  void toggleReelFav(VideoItem v) {
    if (isReelFav(v)) { reelFavorites.removeWhere((e) => e.key == v.key); }
    else { reelFavorites.insert(0, v); }
    _save();
  }
  void markReelSeen(VideoItem v) { if (seenReels.add(v.key)) _save(); }
  void setProgress(VideoItem v, double f) {
    if (f <= 0.02 || f >= 0.98) { progress.remove(v.key); } else { progress[v.key] = f; }
    _save();
  }
  double progressOf(VideoItem v) => progress[v.key] ?? 0;
  void notify(String text) {
    if (!notificationsEnabled) return;
    notifications.insert(0, text);
    if (notifications.length > 50) notifications = notifications.take(50).toList();
    _save();
  }
  void setIntroSeen() { introSeen = true; _save(); }
  void setAgeConfirmed() { ageConfirmed = true; _save(); }
  void setMiniPlayer(bool v) { miniPlayerEnabled = v; _save(); }
  void setNotifications(bool v) { notificationsEnabled = v; _save(); }
  void setDownloadWifiOnly(bool v) { downloadWifiOnly = v; _save(); }
  void setProfileName(String v) { profileName = v; _save(); }
  Future<void> clearAll() async {
    favorites = []; history = []; searches = [];
    await _save();
  }
}
