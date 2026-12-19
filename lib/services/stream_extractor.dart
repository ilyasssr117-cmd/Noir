import 'dart:convert';
import 'http_client.dart';

class StreamResult {
  final List<String> streams;
  final String? embedUrl;
  final String referer;
  const StreamResult(this.streams, this.embedUrl, this.referer);
}

/// Strongest mp4 hunting. Embed is LAST resort.
class StreamExtractor {
  static const _bad = [
    'preroll', 'vast', 'banner', 'promo', 'trailer', 'preview', 'teaser',
    'exoclick', 'trafficjunky', 'ads.', '/ads/', 'adserver', 'popunder', 'clickadu'
  ];
  static bool _isBad(String u) {
    final l = u.toLowerCase();
    return _bad.any(l.contains);
  }

  static int _quality(String u) {
    final l = u.toLowerCase();
    var s = 0;
    if (l.contains('1080')) s += 50;
    if (l.contains('720')) s += 40;
    if (l.contains('480')) s += 20;
    if (l.contains('hd') || l.contains('_hq') || l.contains('high')) s += 15;
    if (l.contains('360') || l.contains('240') || l.contains('low')) s -= 20;
    if (l.contains('.mp4')) s += 10;
    if (l.contains('.m3u8')) s += 5;
    return s;
  }

  static List<String> extractFromHtml(String html, String pageUrl) {
    final found = <String>{};
    void add(String? u) {
      if (u == null || u.isEmpty) return;
      var s = u.replaceAll(r'\/', '/').replaceAll('&amp;', '&').trim();
      if (s.startsWith('//')) s = 'https:$s';
      if (s.startsWith('/')) {
        try {
          s = Uri.parse(pageUrl).resolve(s).toString();
        } catch (_) {
          return;
        }
      }
      if (!s.startsWith('http') || _isBad(s)) return;
      found.add(s);
    }

    final patterns = <RegExp>[
      RegExp(r"""setVideoUrl(?:High|Low|HLS)\s*\(\s*['"]([^'"]+)['"]"""),
      RegExp(r"""(?:video_alt_url|video_url|alt_url)\s*[:=]\s*['"]([^'"]+)['"]"""),
      RegExp(r"""<meta[^>]+property=["']og:video(?::url)?["'][^>]+content=["']([^"']+)["']"""),
      RegExp(r"""<meta[^>]+name=["']twitter:player:stream["'][^>]+content=["']([^"']+)["']"""),
      RegExp(r'"contentUrl"\s*:\s*"([^"]+)"'),
      RegExp(r"""(?:file|src|source|url)\s*[:=]\s*['"](https?://[^'"]+\.(?:mp4|m3u8|webm)(?:\?[^'"]*)?)['"]"""),
      RegExp(r"""<(?:video|source)[^>]+src=["']([^"']+)["']"""),
      RegExp(r"""data-(?:src|video|file|stream)=["']([^"']+\.(?:mp4|m3u8)[^"']*)["']"""),
      RegExp(r"""(https?://[^\s"'<>]+\.(?:mp4|m3u8)(?:\?[^\s"'<>]*)?)"""),
    ];
    for (final p in patterns) {
      for (final m in p.allMatches(html)) {
        add(m.group(1));
      }
    }
    for (final m in RegExp(r"""['"]([A-Za-z0-9+/=]{40,})['"]""").allMatches(html)) {
      try {
        final dec = utf8.decode(base64Decode(m.group(1)!));
        if (dec.startsWith('http') && (dec.contains('.mp4') || dec.contains('.m3u8'))) add(dec);
      } catch (_) {}
    }
    for (final m in RegExp(r'(https%3A%2F%2F[^\s]+)').allMatches(html)) {
      try {
        add(Uri.decodeFull(m.group(1)!));
      } catch (_) {}
    }
    final list = found
        .where((u) => u.contains('.mp4') || u.contains('.m3u8') || u.contains('.webm') || u.contains('get_file'))
        .toList()
      ..sort((a, b) => _quality(b).compareTo(_quality(a)));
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

  static Future<StreamResult> resolve(String pageUrl) async {
    var streams = <String>[];
    final embed = embedGuess(pageUrl);
    final r = await noirGet(pageUrl, referer: pageUrl, timeout: const Duration(seconds: 10));
    if (r != null) {
      streams = extractFromHtml(r.body, pageUrl);
      if (streams.isEmpty && embed != null) {
        // Mine the embed page itself for mp4 before ever using embed.
        final er = await noirGet(embed, referer: pageUrl, timeout: const Duration(seconds: 8));
        if (er != null) streams = extractFromHtml(er.body, embed);
      }
    }
    return StreamResult(streams.take(8).toList(), embed, pageUrl);
  }
}
