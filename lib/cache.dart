import 'dart:convert';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// Thumbnail cache: bounded in count and age, and resized on disk so a
/// 1280px poster is not decoded again and again at full size.
class NoirImageCache extends CacheManager with ImageCacheManager {
  NoirImageCache._()
      : super(
          Config(
            'noirThumbs',
            stalePeriod: const Duration(days: 14),
            maxNrOfCacheObjects: 600,
          ),
        );
  static final NoirImageCache instance = NoirImageCache._();
}

/// Search results kept on disk so Home opens instantly with last time's
/// videos while fresh ones load (stale-while-revalidate).
/// Bytes this app's caches actually own: thumbnail cache + search
/// lists. Scoped to those directories (in both cache and temp, where
/// flutter_cache_manager may place its store) so the Settings number
/// is exactly what Clear Cache can delete, not unrelated system files.
Future<List<Directory>> _cacheDirs() async {
  final dirs = <Directory>[];
  for (final base in [
    await getApplicationCacheDirectory(),
    await getTemporaryDirectory(),
  ]) {
    dirs.add(Directory('${base.path}/noirThumbs'));
    dirs.add(Directory('${base.path}/noir_search'));
  }
  return dirs;
}

Future<int> cacheSizeBytes() async {
  try {
    var total = 0, seen = 0;
    for (final d in await _cacheDirs()) {
      if (!await d.exists()) continue;
      await for (final e in d.list(recursive: true, followLinks: false)) {
        if (e is File) {
          total += await e.length();
          if (++seen > 4000) return total;
        }
      }
    }
    return total;
  } catch (_) {
    return 0;
  }
}

/// Delete thumbnail + search caches and return the size that remains,
/// so Settings can show the refreshed number immediately.
Future<int> clearAllCaches() async {
  try {
    await NoirImageCache.instance.emptyCache();
  } catch (_) {}
  await DiskCache.clear();
  // emptyCache can leave its metadata store behind; remove the owned
  // directories outright so nothing countable survives.
  try {
    for (final d in await _cacheDirs()) {
      if (await d.exists()) await d.delete(recursive: true);
    }
  } catch (_) {}
  return cacheSizeBytes();
}

String formatCacheSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

abstract final class DiskCache {
  static Directory? _dir;
  static const _maxFiles = 24;

  static Future<Directory?> _root() async {
    // Clear Cache deletes the directory; recreate on next use.
    if (_dir != null && await _dir!.exists()) return _dir;
    try {
      final base = await getApplicationCacheDirectory();
      final d = Directory('${base.path}/noir_search');
      if (!await d.exists()) await d.create(recursive: true);
      return _dir = d;
    } catch (_) {
      return null;
    }
  }

  /// Stable across launches (String.hashCode is not guaranteed to be).
  static String _name(String key) {
    var h = 0x811c9dc5;
    for (final c in key.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return '${h.toRadixString(16)}.json';
  }

  static Future<({List<VideoItem> items, DateTime at})?> read(
    String key,
  ) async {
    try {
      final d = await _root();
      if (d == null) return null;
      final f = File('${d.path}/${_name(key)}');
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString()) as Map;
      if (j['k'] != key) return null; // hash collision guard
      final items = (j['items'] as List)
          .map((e) => VideoItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((v) => v.url.isNotEmpty && v.thumb.isNotEmpty)
          .toList();
      if (items.isEmpty) return null;
      return (
        items: items,
        at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String key, List<VideoItem> items) async {
    if (items.isEmpty) return;
    try {
      final d = await _root();
      if (d == null) return;
      final f = File('${d.path}/${_name(key)}');
      await f.writeAsString(
        jsonEncode({
          'k': key,
          'at': DateTime.now().millisecondsSinceEpoch,
          'items': items.map((e) => e.toJson()).toList(),
        }),
        flush: false,
      );
      await _prune(d);
    } catch (_) {}
  }

  static Future<void> _prune(Directory d) async {
    final files = await d.list().where((e) => e is File).cast<File>().toList();
    if (files.length <= _maxFiles) return;
    final stats = <File, DateTime>{};
    for (final f in files) {
      stats[f] = (await f.stat()).modified;
    }
    files.sort((a, b) => stats[a]!.compareTo(stats[b]!));
    for (final f in files.take(files.length - _maxFiles)) {
      try {
        await f.delete();
      } catch (_) {}
    }
  }

  static Future<void> clear() async {
    try {
      final d = await _root();
      if (d != null && await d.exists()) {
        await for (final e in d.list()) {
          try {
            await e.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
