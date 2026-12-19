import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';

import 'net.dart';

/// One playable candidate. [group] identifies the same video across
/// qualities; [label] is the quality shown in the menu.
class StreamCandidate {
  final String url;
  final String group;
  final String label;
  final int rank; // lower = more trusted source field
  const StreamCandidate(this.url, this.group, this.label, this.rank);
}

class Resolved {
  final List<StreamCandidate> candidates; // best group first, quality sorted
  final String? embed;
  const Resolved(this.candidates, this.embed);
}

/// Strongest extraction:
/// 1. Known player fields first (setVideoUrl*, video_alt_url, KVS
///    get_file, og:video, JSON-LD contentUrl), generic URL mining last.
/// 2. Ad / preview / trailer domains and paths rejected outright.
/// 3. Candidates grouped by same-video identity so quality switching
///    can never jump to a different video.
/// 4. HEAD / Range probe: content-type + size validated, tiny files
///    (ads) rejected against the expected duration.
/// 5. Embed only when every direct candidate fails.
/// Regex-heavy page mining runs off the UI isolate so opening a video
/// never drops frames.
Future<List<StreamCandidate>> _extractAsync(String html, String pageUrl) =>
    Isolate.run(() => Streams.extract(html, pageUrl));

abstract final class Streams {
  static final LinkedHashMap<String, ({Resolved r, DateTime at})> _cache =
      LinkedHashMap();
  static const _cacheTtl = Duration(minutes: 8);

  /// Forget a resolved page (stream links can expire or fail).
  static void invalidate(String pageUrl) => _cache.remove(pageUrl);

  static const _adTokens = [
    'preroll',
    'pre-roll',
    'vast',
    'vpaid',
    'banner',
    'promo',
    'trailer',
    'preview',
    'teaser',
    'sample',
    'exoclick',
    'trafficjunky',
    'juicyads',
    'popads',
    'popunder',
    'clickadu',
    'hilltopads',
    'adsterra',
    'propeller',
    'doubleclick',
    'googlesyndication',
    'adserver',
    'ads.',
    '/ads/',
    '_ad.',
    '/ad/',
    'adnetwork',
    'ero-advertising',
    'realsrv',
    'tsyndicate',
    'avads',
    'adxpansion',
    'trafficstars',
    'plugrush',
    'adnium',
  ];

  static bool _isAd(String u) {
    final l = u.toLowerCase();
    return _adTokens.any(l.contains);
  }

  static String _label(String u) {
    final l = u.toLowerCase();
    for (final q in [
      '2160',
      '1440',
      '1080',
      '720',
      '540',
      '480',
      '360',
      '240',
    ]) {
      if (l.contains(q)) return '${q}p';
    }
    if (l.contains('_hq') || l.contains('high') || l.contains('hd'))
      return 'HD';
    if (l.contains('_lq') || l.contains('low') || l.contains('sd')) return 'SD';
    if (l.contains('.m3u8')) return 'Auto';
    return 'Original';
  }

  static int _qualityScore(String u) {
    final l = u.toLowerCase();
    var s = 0;
    if (l.contains('2160')) s += 60;
    if (l.contains('1080')) s += 50;
    if (l.contains('720')) s += 40;
    if (l.contains('480')) s += 20;
    if (l.contains('hd') || l.contains('_hq') || l.contains('high')) s += 15;
    if (l.contains('360') || l.contains('240') || l.contains('low')) s -= 20;
    if (l.contains('.mp4')) s += 10;
    if (l.contains('.m3u8')) s += 5;
    return s;
  }

  /// Same-video identity: strip quality tokens, extension and query.
  static String _group(String u) {
    var s = u.toLowerCase().split('?').first;
    s = s.replaceAll(RegExp(r'\.(mp4|m3u8|webm)$'), '');
    s = s.replaceAll(
      RegExp(r'[-_./](2160|1440|1080|720|540|480|360|240)p?'),
      '',
    );
    s = s.replaceAll(RegExp(r'[-_](hq|lq|hd|sd|high|low|orig|original)'), '');
    return s;
  }

  static List<StreamCandidate> extract(String html, String pageUrl) {
    final found = <String, int>{}; // url -> best (lowest) rank
    void add(String? raw, int rank) {
      if (raw == null || raw.isEmpty) return;
      var s = raw.replaceAll(r'\/', '/').replaceAll('&amp;', '&').trim();
      if (s.startsWith('//')) s = 'https:$s';
      if (s.startsWith('/')) {
        try {
          s = Uri.parse(pageUrl).resolve(s).toString();
        } catch (_) {
          return;
        }
      }
      if (!s.startsWith('http') || _isAd(s)) return;
      final l = s.toLowerCase();
      if (!l.contains('.mp4') &&
          !l.contains('.m3u8') &&
          !l.contains('.webm') &&
          !l.contains('get_file')) {
        return;
      }
      final old = found[s];
      if (old == null || rank < old) found[s] = rank;
    }

    // Ranked patterns: trusted player fields first.
    final patterns = <(RegExp, int)>[
      (RegExp(r'''setVideoUrl(?:High|Low|HLS)\s*\(\s*['"]([^'"]+)['"]'''), 0),
      (
        RegExp(
          r'''(?:video_alt_url|video_url|alt_url)\s*[:=]\s*['"]([^'"]+)['"]''',
        ),
        0,
      ),
      (RegExp(r'''['"](https?://[^'"]*get_file[^'"]*)['"]'''), 1),
      (
        RegExp(
          r'''<meta[^>]+property=["']og:video(?::url)?["'][^>]+content=["']([^"']+)["']''',
        ),
        1,
      ),
      (
        RegExp(
          r'''<meta[^>]+name=["']twitter:player:stream["'][^>]+content=["']([^"']+)["']''',
        ),
        1,
      ),
      (RegExp(r'"contentUrl"\s*:\s*"([^"]+)"'), 1),
      (
        RegExp(
          r'''(?:file|src|source|url)\s*[:=]\s*['"](https?://[^'"]+\.(?:mp4|m3u8|webm)(?:\?[^'"]*)?)['"]''',
        ),
        2,
      ),
      (RegExp(r'''<(?:video|source)[^>]+src=["']([^"']+)["']'''), 2),
      (
        RegExp(
          r'''data-(?:src|video|file|stream)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']''',
        ),
        2,
      ),
      (RegExp(r'''(https?://[^\s"'<>]+\.(?:mp4|m3u8)(?:\?[^\s"'<>]*)?)'''), 3),
    ];
    for (final (p, rank) in patterns) {
      for (final m in p.allMatches(html)) {
        add(m.group(1), rank);
      }
    }
    // Base64-hidden URLs.
    for (final m in RegExp(
      r'''['"]([A-Za-z0-9+/=]{40,})['"]''',
    ).allMatches(html)) {
      try {
        final dec = utf8.decode(base64Decode(m.group(1)!));
        if (dec.startsWith('http')) add(dec, 2);
      } catch (_) {}
    }
    // Percent-encoded URLs.
    for (final m in RegExp(r'(https%3A%2F%2F[^\s]+)').allMatches(html)) {
      try {
        add(Uri.decodeFull(m.group(1)!), 3);
      } catch (_) {}
    }

    final list =
        found.entries
            .map(
              (e) =>
                  StreamCandidate(e.key, _group(e.key), _label(e.key), e.value),
            )
            .toList()
          ..sort((a, b) {
            final r = a.rank.compareTo(b.rank);
            return r != 0
                ? r
                : _qualityScore(b.url).compareTo(_qualityScore(a.url));
          });
    return list;
  }

  static String? embedGuess(String pageUrl) {
    final u = Uri.tryParse(pageUrl);
    if (u == null) return null;
    final host = u.host;
    if (host.contains('xvideos')) {
      final id = RegExp(r'video\.([a-z0-9]+)').firstMatch(pageUrl)?.group(1);
      if (id != null) return 'https://www.xvideos.com/embedframe/$id';
    }
    if (host.contains('pornhub')) {
      final k = u.queryParameters['viewkey'];
      if (k != null) return 'https://www.pornhub.com/embed/$k';
    }
    if (host.contains('x-fetish')) {
      final id = RegExp(r'/video/(\d+)').firstMatch(pageUrl)?.group(1);
      if (id != null) return 'https://x-fetish.tube/embed/$id/';
    }
    if (host.contains('eporner')) {
      final id = RegExp(r'video-([A-Za-z0-9]+)').firstMatch(pageUrl)?.group(1);
      if (id != null) return 'https://www.eporner.com/embed/$id/';
    }
    if (host.contains('redtube')) {
      final id = RegExp(r'/(\d+)').firstMatch(u.path)?.group(1);
      if (id != null) return 'https://embed.redtube.com/?id=$id';
    }
    return null;
  }

  /// Resolve + validate. [expectedSeconds] rejects ad-sized files:
  /// a real video of N minutes is never a 2 MB file.
  static Future<Resolved> resolve(
    String pageUrl, {
    int expectedSeconds = 0,
  }) async {
    final hit = _cache[pageUrl];
    if (hit != null && DateTime.now().difference(hit.at) < _cacheTtl) {
      _cache.remove(pageUrl);
      _cache[pageUrl] = hit; // most recently used
      return hit.r;
    }
    final res = await _resolve(pageUrl, expectedSeconds: expectedSeconds);
    if (res.candidates.isNotEmpty) {
      _cache[pageUrl] = (r: res, at: DateTime.now());
      while (_cache.length > 20) {
        _cache.remove(_cache.keys.first);
      }
    }
    return res;
  }

  static Future<Resolved> _resolve(
    String pageUrl, {
    int expectedSeconds = 0,
  }) async {
    final embed = embedGuess(pageUrl);
    var candidates = <StreamCandidate>[];
    final r = await get(
      pageUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (r != null) candidates = await _extractAsync(r.body, pageUrl);
    if (candidates.isEmpty && embed != null) {
      final er = await get(
        embed,
        referer: pageUrl,
        timeout: const Duration(seconds: 8),
      );
      if (er != null) candidates = await _extractAsync(er.body, embed);
    }
    if (candidates.isEmpty) return Resolved(const [], embed);

    // Probe the top candidates in parallel; keep validated ones.
    final top = candidates.take(8).toList();
    final probes = await Future.wait(top.map((c) => probe(c.url, pageUrl)));
    final valid = <StreamCandidate>[];
    for (var i = 0; i < top.length; i++) {
      final p = probes[i];
      if (!p.ok) continue;
      // Size sanity: expected >= 3 min but file < 3 MB => ad/preview.
      if (expectedSeconds >= 180 && p.bytes > 0 && p.bytes < 3 * 1024 * 1024)
        continue;
      valid.add(top[i]);
    }
    // If probing killed everything (strict CDN), fall back to unprobed
    // trusted-rank candidates rather than showing nothing.
    final pool = valid.isNotEmpty
        ? valid
        : top.where((c) => c.rank <= 1).toList();
    if (pool.isEmpty) return Resolved(const [], embed);

    // Best group = group of the highest-ranked candidate; qualities of
    // that group first, other groups after as failure fallback only.
    final bestGroup = pool.first.group;
    final same = pool.where((c) => c.group == bestGroup).toList()
      ..sort((a, b) => _qualityScore(b.url).compareTo(_qualityScore(a.url)));
    // One entry per quality label.
    final seen = <String>{};
    same.retainWhere((c) => seen.add(c.label));
    final rest = pool.where((c) => c.group != bestGroup).toList();
    return Resolved([...same, ...rest], embed);
  }
}
