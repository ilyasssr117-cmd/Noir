import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:encrypt/encrypt.dart' as enc;

import 'net.dart';

/// One playable candidate. [group] identifies the same video across
/// qualities; [label] is the quality shown in the menu. [referer] is
/// the Referer this candidate's CDN demands ('' = the watch page);
/// [hls] forces the HLS format hint for extension-less playlists and
/// disguised segments (.txt/.woff2 TS).
class StreamCandidate {
  final String url;
  final String group;
  final String label;
  final int rank; // lower = more trusted source field
  final String referer;
  final bool hls;

  /// Progressive file (mp4) served from a URL AVPlayer cannot sniff
  /// (.php endpoint, no extension): needs VideoFormat.other hint or
  /// init hangs while the server happily serves 206 bytes.
  final bool progressive;
  const StreamCandidate(
    this.url,
    this.group,
    this.label,
    this.rank, {
    this.referer = '',
    this.hls = false,
    this.progressive = false,
  });

  StreamCandidate copyWith({
    String? referer,
    bool? hls,
    bool? progressive,
    int? rank,
  }) => StreamCandidate(
    url,
    group,
    label,
    rank ?? this.rank,
    referer: referer ?? this.referer,
    hls: hls ?? this.hls,
    progressive: progressive ?? this.progressive,
  );
}

class Resolved {
  final List<StreamCandidate> candidates; // best group first, quality sorted
  final String? embed;

  /// How long candidates may be cached. Short-token sources
  /// (thotchicks 120s) set this low so playback re-extracts fresh.
  final Duration ttl;
  const Resolved(
    this.candidates,
    this.embed, {
    this.ttl = const Duration(minutes: 8),
  });
}

enum StreamFormat { unknown, hls, progressive }

/// Format from evidence, not the URL: probe content-type and magic
/// bytes first, extension only as a last hint. A progressive mp4
/// behind remote_control.php / get_file must not be treated as
/// unknown (AVPlayer init stalls) nor forced HLS.
StreamFormat detectStreamFormat(
  String url, {
  String contentType = '',
  List<int> head = const [],
}) {
  final type = contentType.toLowerCase();
  final text = head.isEmpty
      ? ''
      : String.fromCharCodes(head.take(16).where((b) => b < 128));
  if (type.contains('mpegurl') || text.startsWith('#EXTM3U')) {
    return StreamFormat.hls;
  }
  final ftyp =
      head.length >= 8 && String.fromCharCodes(head.sublist(4, 8)) == 'ftyp';
  if (ftyp || type.startsWith('video/')) return StreamFormat.progressive;
  final l = url.toLowerCase().split('?').first;
  if (l.endsWith('.m3u8')) return StreamFormat.hls;
  if (l.endsWith('.mp4') || l.endsWith('.webm') || l.endsWith('.mov')) {
    return StreamFormat.progressive;
  }
  // remote_control.php?file=..._720.mp4 — the mp4 lives in the query.
  if (url.toLowerCase().contains('.mp4')) return StreamFormat.progressive;
  // Disguised TS segments (.txt/.woff2) only ever ride inside an HLS
  // playlist the site profile already flagged; a bare one is unknown.
  return StreamFormat.unknown;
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

/// Per-source extraction profiles. Live verification 2026-12-21
/// (noir-live-verification.txt): 31 working, 7 broken (fixed same
/// day, see fix7), 7 cannot-verify-from-VM (IP-bound/timeout);
/// iOS playback is device-pending for all. Each site uses its own
/// mechanism first; generic mining is only the fallback.
///  - kvs: flashvars video_alt_url / get_file (session cookie required)
///  - mediaDefinitions: videoUrl is a JSON endpoint listing qualities
///  - setVideoUrl: player setter calls
///  - contentUrl: JSON-LD contentUrl
///  - fileSrc: JW/file: config
///  - rawHls: mined .m3u8 playlist
const Map<String, String> kSourceProfiles = {
  'enwww.ifuqyou.com': 'kvs',
  'watchporn.to': 'kvs',
  'www.porngo.com': 'kvs',
  'www.porntrex.com': 'kvs',
  'www.whoreshub.com': 'kvs',
  'x-fetish.tube': 'kvs',
  'findhername.net': 'kvs',
  'hornyfans.to': 'kvs',
  'hornyfap.tv': 'kvs',
  'leak.xxx': 'kvs',
  'pimpbunny.com': 'rawHls',
  'porn4fans.com': 'kvs',
  'porndd.com': 'kvs',
  'shareanynudes.com': 'kvs',
  'sheeshfans.com': 'kvs',
  'thothd.com': 'kvs',
  'tsthots.com': 'kvs',
  'ultrathots.com': 'kvs',
  'viralxxxporn.com': 'kvs',
  'www.3movs.com': 'kvs',
  'x-tg.tube': 'kvs',
  'xxthots.com': 'kvs',
  'www.redtube.com': 'mediaDefinitions',
  'www.youporn.com': 'mediaDefinitions',
  'www.tube8.com': 'mediaDefinitions',
  'www.xnxx.com': 'setVideoUrl',
  'gotanynudes.com': 'contentUrl',
  'thotslife.com': 'contentUrl',
  'www.tnaflix.com': 'fileSrc',
  'thotflix.com': 'fileSrc',
  // xxbrits is KVS flashvars; rawHls picked sponsored live-cam
  // playlists and discarded the real get_file (live 2026-12-21).
  'xxbrits.com': 'kvs',
  // porntn: hosted KVS pages + no-player doorway pages linking to
  // porndd.com (live 2026-12-21, 10/14 hosted, 4/14 doorway).
  'porntn.com': 'porntnDoorway',
  // Re-added 2026-12-19, each solved + verified per-site (notes):
  'www.eporner.com': 'epornerXhr', // page hash -> derived -> /xhr/video
  'fullporner.com': 'fullpornerPlayer', // /player/{rawId}/{bitmask}
  'thotchicks.com': 'thotplayAes', // thotplay embed, AES videoURL
  'www.youjizz.com': 'dataEncodings', // signed mp4/HLS in page
  'hornyleak.tv': 'hdplayerChain', // embed -> hdplayer -> HLS master
  'influencersgonewild.com': 'fluidMp4', // direct mp4, CDN host rewrite
  'leakporner.com': 'kauEmbed', // kau API -> host dispatch (luluvids)
  'leakslove.com': 'lplaygoPacked', // PLAYER 02 packed JW config
  // Added 2026-12-20 (see PORNONE/FPO/ALLPORNSTREAM/FEETTUBE notes):
  'pornone.com': 'pornoneVid2', // vid2 signed mp4 matching video id
  'www.fpo.xxx': 'kvsFlashvars', // flashvars get_file LQ/720p only
  'www.thepornbang.com': 'kvsFlashvars', // flashvars get_stream only
  'allpornstream.com': 'apsMirrors', // RSC embed_url mirrors
  'feettube.net': 'xtremestream', // xs1 HLS or proto_api AES segments
  'x-x-x.tube': 'kvs', // VXTUBE straight source, root-cookie warmup
};

/// Profiles with a dedicated per-site extractor in _resolveSite.
/// A dedicated failure must NOT silently degrade into generic
/// mining: it returns no candidates (embed only) and is logged.
const Set<String> kDedicatedProfiles = {
  'epornerXhr',
  'fullpornerPlayer',
  'thotplayAes',
  'dataEncodings',
  'hdplayerChain',
  'fluidMp4',
  'kauEmbed',
  'porntnDoorway',
  'lplaygoPacked',
  'pornoneVid2',
  'kvsFlashvars',
  'apsMirrors',
  'xtremestream',
};

/// The extraction profile that actually drives dispatch for [host]
/// (www/enmob/tv subdomain variants of a registered host included).
String? profileForHost(String host) {
  final h = host.toLowerCase();
  final exact = kSourceProfiles[h];
  if (exact != null) return exact;
  for (final e in kSourceProfiles.entries) {
    final core = e.key.replaceFirst(RegExp(r'^(www|enwww|enmob|tv)\.'), '');
    if (h == core || h.endsWith('.$core')) return e.value;
  }
  return null;
}

abstract final class Streams {
  static final LinkedHashMap<String, ({Resolved r, DateTime at})> _cache =
      LinkedHashMap();

  static final Map<String, int> _gens = {};

  /// Forget a resolved page (stream links can expire or fail).
  /// Also bumps the page generation: an in-flight resolve from
  /// before invalidation is neither joined by new callers nor
  /// allowed to repopulate the cache when it lands.
  static void invalidate(String pageUrl) {
    _gens[pageUrl] = (_gens[pageUrl] ?? 0) + 1;
    _cache.remove(pageUrl);
    _flight.remove(pageUrl);
    clearProbeCache();
  }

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
    'poster',
    'screenshot',
    '/thumbs/',
    'thumb_',
    '_thumb.',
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
    if (l.contains('_hq') || l.contains('high') || l.contains('hd')) {
      return 'HD';
    }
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

  static List<StreamCandidate> extract(String rawHtml, String pageUrl) {
    // JSON-escaped pages hide every URL behind \/ and \u0026; mining
    // the unescaped copy finds them (youjizz had 27 mp4s, 0 found).
    final html = rawHtml
        .replaceAll(r'\/', '/')
        .replaceAll(r'\u0026', '&')
        .replaceAll(r'\u003d', '=');
    final found = <String, int>{}; // url -> best (lowest) rank
    void add(String? raw, int rank) {
      if (raw == null || raw.isEmpty) return;
      var s = raw.replaceAll(r'\/', '/').replaceAll('&amp;', '&').trim();
      // download=true variants serve an attachment/placeholder on some
      // CDNs; the plain URL is the stream.
      s = s
          .replaceAll(RegExp(r'[?&]download=true'), '')
          .replaceAll(RegExp(r'[?&]download_filename=[^&]*'), '');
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
      // Image candidates are never streams: contentUrl/og fields on
      // thotslife/gotanynudes carry the poster jpg at trusted rank,
      // which then filtered out the real mp4 (live 2026-12-21).
      if (RegExp(
        r'\.(jpg|jpeg|png|gif|webp|svg)(\?|$)',
      ).hasMatch(l.split('#').first)) {
        return;
      }
      // Trusted player fields (rank <= 1) may carry extension-less
      // token URLs (mediaDefinitions); generic mining must show an
      // extension. Probing still validates content-type either way.
      if (rank >= 2 &&
          !l.contains('.mp4') &&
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
      // mediaDefinitions / JW-style JSON: "videoUrl":"...mp4"
      (
        RegExp(
          r'''"(?:videoUrl|video_url|streamUrl|stream_url|hlsUrl|mp4Url)"\s*:\s*"([^"]+)"''',
        ),
        1,
      ),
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
              (e) => StreamCandidate(
                e.key,
                _group(e.key),
                _label(e.key),
                e.value,
                hls: detectStreamFormat(e.key) == StreamFormat.hls,
                progressive:
                    detectStreamFormat(e.key) == StreamFormat.progressive,
              ),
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
  static final Map<String, Future<Resolved>> _flight = {};

  static Future<Resolved> resolve(String pageUrl, {int expectedSeconds = 0}) {
    // One in-flight resolve per page AND generation: rebuilds share
    // it, but a post-invalidate caller never joins a stale flight.
    final existing = _flight[pageUrl];
    if (existing != null) return existing;
    final gen = _gens[pageUrl] ?? 0;
    late final Future<Resolved> flight;
    flight = () async {
      try {
        return await _resolveCached(
          pageUrl,
          expectedSeconds: expectedSeconds,
          gen: gen,
        );
      } finally {
        if (identical(_flight[pageUrl], flight)) _flight.remove(pageUrl);
      }
    }();
    _flight[pageUrl] = flight;
    return flight;
  }

  static Future<Resolved> _resolveCached(
    String pageUrl, {
    int expectedSeconds = 0,
    int gen = 0,
  }) async {
    final hit = _cache[pageUrl];
    if (hit != null && DateTime.now().difference(hit.at) < hit.r.ttl) {
      _cache.remove(pageUrl);
      _cache[pageUrl] = hit; // most recently used
      return hit.r;
    }
    final res = await _resolve(pageUrl, expectedSeconds: expectedSeconds);
    if (res.candidates.isNotEmpty && gen == (_gens[pageUrl] ?? 0)) {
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
    // Per-site verified methods first; generic mining is the fallback.
    final site = await _resolveSite(pageUrl);
    if (site != null && site.candidates.isNotEmpty) {
      final valid = await _probeBatch(
        site.candidates.take(8).toList(),
        pageUrl,
        expectedSeconds,
      );
      // Strict CDNs (fullporner rejects some egress IPs outright)
      // must not erase a verified extraction: unprobed trusted
      // candidates still go to the player, which is the real test.
      final pool = valid.isNotEmpty ? valid : site.candidates;
      final seen = <String>{};
      final same = pool.where((c) => seen.add(c.label)).toList();
      return Resolved(same, embed, ttl: site.ttl);
    }
    final profile = profileForHost(
      Uri.tryParse(pageUrl)?.host.toLowerCase() ?? '',
    );
    if (profile != null && kDedicatedProfiles.contains(profile)) {
      // Dedicated extractor produced nothing: do not guess with
      // generic mining (signed/token URLs would be wrong anyway).
      Diag.note('streams.dedicatedEmpty.$profile', StateError('no stream'));
      return Resolved(const [], embed);
    }
    var candidates = <StreamCandidate>[];
    // VXTUBE method for the KVS tube family (x-fetish/x-tg/x-x-x):
    // visit the site root FIRST so kt_acctoken is set, then the
    // video page sets kt_qparams; without that order get_file
    // 403s even with cookies (live-verified 2026-12-21: root+page
    // -> probe 206 video/mp4 on all three). Playback/download/
    // probe already send sessionCookies + Origin (net.headers).
    final pageHost = Uri.tryParse(pageUrl)?.host.toLowerCase() ?? '';
    if (pageHost == 'x-fetish.tube' ||
        pageHost == 'x-tg.tube' ||
        pageHost == 'x-x-x.tube') {
      final origin = Uri.parse(pageUrl).origin;
      await get('$origin/',
          referer: '$origin/', timeout: const Duration(seconds: 8));
    }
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
    candidates = await _expandJsonEndpoints(candidates, pageUrl);
    // Shared-profile dispatch: prefer candidates from the profile's
    // own verified field; only if none exist keep the wider pool
    // (logged), so a field rename is visible in diagnostics.
    if (profile != null && candidates.isNotEmpty) {
      bool fromProfile(StreamCandidate c) => switch (profile) {
        'setVideoUrl' => c.rank == 0,
        'kvs' || 'mediaDefinitions' || 'contentUrl' => c.rank <= 1,
        'fileSrc' => c.rank <= 2,
        'rawHls' => c.hls,
        _ => true,
      };
      final own = candidates.where(fromProfile).toList();
      if (own.isNotEmpty) {
        candidates = own;
      } else {
        Diag.note(
          'streams.profileFieldMissing.$profile',
          StateError('verified field absent'),
        );
      }
    }
    if (candidates.isEmpty) return Resolved(const [], embed);

    // Probe in batches; keep validated ones. Poster/preview candidates
    // can fill the first batch (youporn/tube8) while the real stream
    // sits lower, so a second batch runs only if the first found none.
    var top = candidates.take(8).toList();
    var valid = await _probeBatch(top, pageUrl, expectedSeconds);
    for (
      var off = 8;
      valid.isEmpty && off < 24 && off < candidates.length;
      off += 8
    ) {
      final more = candidates.skip(off).take(8).toList();
      valid = await _probeBatch(more, pageUrl, expectedSeconds);
      if (valid.isNotEmpty) top = more;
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

  /// mediaDefinitions sites (redtube/youporn/tube8): the trusted
  /// videoUrl is a JSON endpoint returning [{quality, videoUrl}...].
  /// Fetch it (referer + cookie) and mine the real stream URLs.
  static Future<List<StreamCandidate>> _expandJsonEndpoints(
    List<StreamCandidate> candidates,
    String pageUrl,
  ) async {
    final endpoints = candidates
        .where(
          (c) =>
              c.rank <= 1 &&
              !c.url.toLowerCase().contains('.mp4') &&
              !c.url.toLowerCase().contains('.m3u8') &&
              !c.url.toLowerCase().contains('get_file'),
        )
        .take(2)
        .toList();
    if (endpoints.isEmpty) return candidates;
    final expanded = <StreamCandidate>[];
    for (final e in endpoints) {
      final r = await get(
        e.url,
        referer: pageUrl,
        timeout: const Duration(seconds: 8),
      );
      if (r == null) continue;
      for (final c in extract(r.body, pageUrl)) {
        expanded.add(StreamCandidate(c.url, c.group, c.label, 0));
      }
    }
    if (expanded.isEmpty) return candidates;
    final seen = <String>{};
    return [
      ...expanded.where((c) => seen.add(c.url)),
      ...candidates.where((c) => seen.add(c.url)),
    ];
  }

  // ---- Per-site verified methods (2026-12-19, see *_NOTES.md) ----

  static Future<Resolved?> _resolveSite(String pageUrl) async {
    final host = Uri.tryParse(pageUrl)?.host.toLowerCase() ?? '';
    final profile = profileForHost(host);
    try {
      return switch (profile) {
        'epornerXhr' => await _eporner(pageUrl),
        'fullpornerPlayer' => await _fullporner(pageUrl),
        'thotplayAes' => await _thotchicks(pageUrl),
        'dataEncodings' => await _youjizz(pageUrl),
        'hdplayerChain' => await _hornyleak(pageUrl),
        'fluidMp4' => await _influencers(pageUrl),
        'kauEmbed' => await _leakporner(pageUrl),
        'porntnDoorway' => await _porntn(pageUrl),
        'lplaygoPacked' => await _leakslove(pageUrl),
        'pornoneVid2' => await _pornone(pageUrl),
        'kvsFlashvars' => await _kvsFlashvars(pageUrl),
        'apsMirrors' => await _allPornStream(pageUrl),
        'xtremestream' => await _feettube(pageUrl),
        _ => null, // shared profile: field-ranked extraction in _resolve
      };
    } catch (e) {
      Diag.note('streams.dedicated.$profile', e);
      return null;
    }
  }

  static int _heightOf(String label) =>
      int.tryParse(RegExp(r'(\d+)').firstMatch(label)?.group(1) ?? '') ?? 0;

  static List<StreamCandidate> _sorted(List<StreamCandidate> list) =>
      list..sort((a, b) => _heightOf(b.label).compareTo(_heightOf(a.label)));

  /// eporner: page hash (32 hex) -> 4x8 hex chunks -> base36 joined
  /// -> GET /xhr/video/{id}?hash=... -> sources.mp4/hls. Signed URLs
  /// live ~2h; available must be true (failure still carries stubs).
  static String epornerDerivedHash(String h) => [
    for (var i = 0; i < 32; i += 8)
      int.parse(h.substring(i, i + 8), radix: 16).toRadixString(36),
  ].join();

  static Future<Resolved?> _eporner(String pageUrl) async {
    final id = RegExp(r'video-([A-Za-z0-9]+)').firstMatch(pageUrl)?.group(1);
    if (id == null) return null;
    final page = await get(
      pageUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    final hash = RegExp(
      r'''hash\s*[:=]\s*["']([\da-f]{32})''',
    ).firstMatch(page.body);
    if (hash == null) return null;
    final xhr =
        'https://www.eporner.com/xhr/video/$id'
        '?hash=${epornerDerivedHash(hash.group(1)!)}'
        '&domain=www.eporner.com&pixelRatio=3&playerWidth=0&playerHeight=0'
        '&fallback=false&embed=false&supportedFormats=hls,dash,vp9,mp4'
        '&_=${DateTime.now().millisecondsSinceEpoch}';
    final r = await get(
      xhr,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (r == null) return null;
    final j = jsonDecode(r.body);
    if (j is! Map || j['available'] != true) return null;
    final sources = j['sources'];
    if (sources is! Map) return null;
    final out = <StreamCandidate>[];
    final mp4 = sources['mp4'];
    if (mp4 is Map) {
      mp4.forEach((label, info) {
        final src = info is Map ? (info['src'] ?? '').toString() : '';
        if (src.startsWith('http')) {
          out.add(
            StreamCandidate(src, 'eporner:$id', '$label', 0, referer: pageUrl),
          );
        }
      });
    }
    final hls = sources['hls'];
    if (hls is Map && hls['auto'] is Map) {
      final src = (hls['auto']['src'] ?? '').toString();
      if (src.startsWith('http')) {
        out.add(
          StreamCandidate(
            src,
            'eporner:$id',
            'Auto',
            0,
            referer: pageUrl,
            hls: true,
          ),
        );
      }
    }
    if (out.isEmpty) return null;
    return Resolved(_sorted(out), null, ttl: const Duration(minutes: 30));
  }

  /// fullporner: /player/{rawId}/{bitmask} iframe; real id = rawId
  /// reversed; stream = xiaoshenke.net/vid/{id}/{quality} (302 to a
  /// tokenized CDN URL, ~1h). Referer must be the site root.
  static Future<Resolved?> _fullporner(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: 'https://fullporner.com/',
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    final m = RegExp(r'/player/([^/"]+)/(\d+)').firstMatch(page.body);
    if (m == null) return null;
    final id = m.group(1)!.split('').reversed.join();
    final bitmask = int.parse(m.group(2)!);
    const qualities = {1: 360, 2: 480, 4: 720, 8: 1080};
    final out = <StreamCandidate>[
      for (final e in qualities.entries)
        if (bitmask & e.key != 0)
          StreamCandidate(
            'https://xiaoshenke.net/vid/$id/${e.value}',
            'fullporner:$id',
            '${e.value}p',
            0,
            referer: 'https://fullporner.com/',
          ),
    ];
    if (out.isEmpty) return null;
    return Resolved(_sorted(out), null, ttl: const Duration(minutes: 20));
  }

  /// thotchicks: thotplay embed carries AES-encrypted videoURL
  /// (CryptoJS/OpenSSL Salted__, passphrase in page, rotates every
  /// fetch). Token TTL 120s: extract at play time, cache 45s max.
  /// Segments demand the embed URL as Referer.
  static Future<Resolved?> _thotchicks(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    final id = RegExp(r'thotplay\.com/e/([A-Za-z0-9]+)').firstMatch(page.body);
    if (id == null) return null;
    final embed = 'https://thotplay.com/e/${id.group(1)}';
    final r = await get(
      embed,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (r == null) return null;
    final encM = RegExp(
      r'''videoURL\s*=\s*['"]([^'"]+)['"]''',
    ).firstMatch(r.body);
    final keyM = RegExp(
      r'''decryptLink\([^,]+,\s*['"]([^'"]+)['"]''',
    ).firstMatch(r.body);
    if (encM == null || keyM == null) return null;
    final master = cryptoJsDecrypt(encM.group(1)!, keyM.group(1)!);
    if (master == null || !master.startsWith('http')) return null;
    // Variants from the master, each with its own token; fall back to
    // the master itself (adaptive) when listing fails.
    final out = <StreamCandidate>[];
    final masterResp = await get(
      master,
      referer: embed,
      timeout: const Duration(seconds: 8),
    );
    if (masterResp != null) {
      final lines = masterResp.body.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final res = RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(lines[i]);
        if (res == null) continue;
        for (var k = i + 1; k < lines.length; k++) {
          final line = lines[k].trim();
          if (line.isEmpty || line.startsWith('#')) continue;
          final url = Uri.parse(master).resolve(line).toString();
          out.add(
            StreamCandidate(
              url,
              'thotchicks:${id.group(1)}',
              '${res.group(1)}p',
              0,
              referer: embed,
              hls: true,
            ),
          );
          break;
        }
      }
    }
    if (out.isEmpty) {
      out.add(
        StreamCandidate(
          master,
          'thotchicks:${id.group(1)}',
          'Auto',
          0,
          referer: embed,
          hls: true,
        ),
      );
    }
    return Resolved(_sorted(out), null, ttl: const Duration(seconds: 45));
  }

  /// CryptoJS AES passphrase decrypt: OpenSSL Salted__ payload,
  /// EVP_BytesToKey (MD5, 1 iteration) -> AES-256 key + IV, CBC/PKCS7.
  static String? cryptoJsDecrypt(String base64Payload, String passphrase) {
    try {
      final raw = base64Decode(base64Payload);
      if (raw.length < 16 ||
          utf8.decode(raw.sublist(0, 8), allowMalformed: true) != 'Salted__') {
        return null;
      }
      final salt = raw.sublist(8, 16);
      final cipherText = raw.sublist(16);
      final pass = utf8.encode(passphrase);
      final derived = BytesBuilder();
      var prev = <int>[];
      while (derived.length < 48) {
        prev = crypto.md5.convert([...prev, ...pass, ...salt]).bytes;
        derived.add(prev);
      }
      final dk = derived.takeBytes();
      final aes = enc.Encrypter(
        enc.AES(
          enc.Key(Uint8List.fromList(dk.sublist(0, 32))),
          mode: enc.AESMode.cbc,
        ),
      );
      return aes.decrypt(
        enc.Encrypted(Uint8List.fromList(cipherText)),
        iv: enc.IV(Uint8List.fromList(dk.sublist(32, 48))),
      );
    } catch (_) {
      return null;
    }
  }

  /// youjizz: dataEncodings JSON in page, signed mp4 + HLS per
  /// quality (~24h). HLS entries contain '_hls' in the filename.
  static Future<Resolved?> _youjizz(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: 'https://www.youjizz.com/',
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    final m = RegExp(
      r'var dataEncodings\s*=\s*(\[.*?\]);',
      dotAll: true,
    ).firstMatch(page.body);
    if (m == null) return null;
    final list = jsonDecode(m.group(1)!);
    if (list is! List) return null;
    final group = 'youjizz:${Uri.parse(pageUrl).path}';
    final out = <StreamCandidate>[];
    for (final e in list) {
      if (e is! Map) continue;
      var file = (e['filename'] ?? '').toString();
      if (file.startsWith('//')) file = 'https:$file';
      if (!file.startsWith('http') || _isAd(file)) continue;
      final name = (e['name'] ?? '').toString();
      final isHls = file.contains('_hls');
      // Prefer progressive mp4 (downloadable, Range-verified); keep
      // the Auto HLS as adaptive fallback. Per-quality HLS duplicates
      // the mp4 labels, so skip those.
      if (isHls && name != 'Auto') continue;
      out.add(
        StreamCandidate(
          file,
          group,
          name.isEmpty ? _label(file) : name,
          0,
          referer: 'https://www.youjizz.com/',
          hls: isHls,
        ),
      );
    }
    if (out.isEmpty) return null;
    return Resolved(_sorted(out), null, ttl: const Duration(hours: 2));
  }

  /// hornyleak: /embed/{id}/ -> hdplayer.gives embed -> JW file:
  /// HLS master (extension-less, segments disguised as .txt TS).
  static Future<Resolved?> _hornyleak(String pageUrl) async {
    final id = RegExp(r'/video/(\d+)/').firstMatch(pageUrl)?.group(1);
    if (id == null) return null;
    final embedUrl = 'https://www.hornyleak.tv/embed/$id/';
    final embed = await get(
      embedUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (embed == null) return null;
    final player = RegExp(
      r'''<iframe[^>]+src=["'](https://[^"']+/embed/[^"']+)["']''',
    ).firstMatch(embed.body);
    if (player == null) return null;
    final playerUrl = player.group(1)!;
    var r = await get(
      playerUrl,
      referer: embedUrl,
      timeout: const Duration(seconds: 15),
    );
    r ??= await get(
      playerUrl,
      referer: embedUrl,
      timeout: const Duration(seconds: 15),
    );
    if (r == null) return null;
    final file = RegExp(
      r'''file:\s*["'](https://[^"']+)["']\s*,\s*type:\s*["']hls["']''',
    ).firstMatch(r.body);
    if (file == null) return null;
    return Resolved(
      [
        StreamCandidate(
          file.group(1)!,
          'hornyleak:$id',
          'Auto',
          0,
          referer: playerUrl,
          hls: true,
        ),
      ],
      null,
      ttl: const Duration(minutes: 30),
    );
  }

  /// influencersgonewild: direct mp4, but stored CDN host is often
  /// dead — the page's own JS rewrites to cdn04/cdn05. Referer must
  /// be non-www. Photo-only posts return null (generic fallback).
  static Future<Resolved?> _influencers(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: 'https://influencersgonewild.com/',
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    final m = RegExp(
      r'''<video[^>]*>\s*<source\s+src=["']([^"']+)["'][^>]*type=["']video/mp4["']''',
    ).firstMatch(page.body);
    final raw =
        m?.group(1) ??
        RegExp(
          r'''(https://cdn\d+\.influencersgonewild\.net/videos/[^"']+\.mp4)''',
        ).firstMatch(page.body)?.group(1);
    if (raw == null) return null;
    final hosts = RegExp(
      r'cdn_hosts\s*=\s*\[([^\]]+)\]',
    ).firstMatch(page.body)?.group(1);
    final live = hosts == null
        ? ['cdn05', 'cdn04']
        : RegExp(
            r'"(cdn\d+)"',
          ).allMatches(hosts).map((e) => e.group(1)!).toList();
    if (live.isEmpty) live.addAll(['cdn05', 'cdn04']);
    final path = Uri.parse(raw).path;
    final out = <StreamCandidate>[
      for (var i = 0; i < live.length; i++)
        StreamCandidate(
          'https://${live[i]}.influencersgonewild.net$path',
          'igw:$path',
          i == 0 ? 'Original' : 'Mirror',
          i,
          referer: pageUrl,
        ),
    ];
    return Resolved(out, null, ttl: const Duration(hours: 2));
  }

  /// porntn: hosted videos carry standard KVS flashvars; doorway
  /// videos have a no-player holder whose btn-play links to the same
  /// slug on porndd.com (live 2026-12-21: 10/14 hosted, 4/14
  /// doorway; both routes probe 206 with the page session cookie).
  static Future<Resolved?> _porntn(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    var candidates = extract(page.body, pageUrl)
        .where((c) => c.rank <= 1)
        .map((c) => c.copyWith(referer: pageUrl))
        .toList();
    if (candidates.isEmpty) {
      final door = RegExp(
        r'''class="btn-play"[^>]*href=["']([^"']+)["']|href=["']([^"']+)["'][^>]*class="btn-play"''',
      ).firstMatch(page.body);
      final target = door?.group(1) ?? door?.group(2);
      if (target == null || !target.startsWith('http')) return null;
      final hostPage = await get(
        target,
        referer: pageUrl,
        timeout: const Duration(seconds: 10),
      );
      if (hostPage == null) return null;
      candidates = extract(hostPage.body, target)
          .where((c) => c.rank <= 1)
          .map((c) => c.copyWith(referer: target))
          .toList();
    }
    if (candidates.isEmpty) return null;
    return Resolved(candidates, null, ttl: const Duration(minutes: 20));
  }

  /// leakporner: kau API (nonce from page) per player, dispatch on
  /// the EMBED HOST (player numbering rotates per video, live
  /// 2026-12-21). player1 = luluvids on both sampled videos: packed
  /// JW config -> HLS master, probe 200 mpegurl. vidara CDN 404s,
  /// my3cloud is Cloudflare-blocked (not bypassed), streamtape
  /// tokens are IP-bound; those hosts are skipped, not guessed.
  static Future<Resolved?> _leakporner(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: 'https://tv.leakporner.com/',
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    final postId = RegExp(
      r'id="kauvideo"[^>]*data-post-id="(\d+)"',
    ).firstMatch(page.body);
    final cfg = RegExp(r'kauCfg\s*=\s*(\{[^}]+\})').firstMatch(page.body);
    if (postId == null || cfg == null) return null;
    final cfgJson = jsonDecode(cfg.group(1)!.replaceAll(r'\/', '/'));
    final api = (cfgJson['api'] ?? '').toString();
    final nonce = (cfgJson['nonce'] ?? '').toString();
    if (api.isEmpty || nonce.isEmpty) return null;
    final players =
        RegExp(
            r'data-player="(player\d+)"',
          ).allMatches(page.body).map((e) => e.group(1)!).toSet().toList()
          ..sort();
    for (final player in players.isEmpty ? ['player1'] : players) {
      final kau = await postJson(
        api,
        {'id': postId.group(1), 'p': player},
        referer: pageUrl,
        extraHeaders: {
          'X-WP-Nonce': nonce,
          'Origin': 'https://tv.leakporner.com',
        },
      );
      if (kau == null) continue;
      final embedUrl = (jsonDecode(kau.body)['u'] ?? '').toString();
      final host = Uri.tryParse(embedUrl)?.host.toLowerCase() ?? '';
      if (!host.contains('luluvids')) continue; // only verified host
      final embed = await get(
        embedUrl,
        referer: pageUrl,
        timeout: const Duration(seconds: 10),
      );
      if (embed == null) continue;
      final unpacked = unpackDeanEdwards(embed.body) ?? embed.body;
      final file = RegExp(
        r'''sources:\s*\[\{file:"([^"]+)"\}''',
      ).firstMatch(unpacked);
      if (file == null) continue;
      return Resolved(
        [
          StreamCandidate(
            file.group(1)!,
            'leakporner:${postId.group(1)}',
            'Auto',
            0,
            referer: embedUrl,
            hls: true,
          ),
        ],
        null,
        ttl: const Duration(minutes: 10),
      );
    }
    return null;
  }

  /// leakslove: PLAYER 02 (lplaygo -> luplaylu) Dean Edwards packed
  /// JW config -> HLS master (AES-128 segments, standard). Token
  /// rotates per fetch: extract at play time, short cache.
  static Future<Resolved?> _leakslove(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: 'https://leakslove.com/',
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    final tabs = RegExp(
      r'''<a[^>]+class="myLink"[^>]+href=["']([^"']+)["']''',
    ).allMatches(page.body).map((e) => e.group(1)!).toList();
    final embedUrl =
        tabs.where((u) => u.contains('lplaygo')).firstOrNull ??
        (tabs.length > 1 ? tabs[1] : null);
    if (embedUrl == null) return null;
    final embed = await get(
      embedUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 15),
    );
    if (embed == null) return null;
    final unpacked = unpackDeanEdwards(embed.body);
    if (unpacked == null) return null;
    final file = RegExp(
      r'''sources:\[\{file:"([^"]+)"\}''',
    ).firstMatch(unpacked);
    if (file == null) return null;
    return Resolved(
      [
        StreamCandidate(
          file.group(1)!,
          'leakslove:$embedUrl',
          'Auto',
          0,
          referer: embedUrl,
          hls: true,
        ),
      ],
      null,
      ttl: const Duration(minutes: 10),
    );
  }

  /// Dean Edwards packer unpack (no eval): parse p/a/c/k args and
  /// substitute base-a word tokens, highest index first.
  static String? unpackDeanEdwards(String html) {
    final start = html.indexOf('eval(function(p,a,c,k,e,d)');
    if (start < 0) return null;
    final tail = html.substring(start);
    // Args: ('<p>',<a>,<c>,'<k>'.split('|'))
    final m = RegExp(
      r"""\('((?:\\.|[^'\\])*)'\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*'((?:\\.|[^'\\])*)'\.split\('\|'\)""",
      dotAll: true,
    ).firstMatch(tail);
    if (m == null) return null;
    String unescape(String s) => s
        .replaceAll(r"\'", "'")
        .replaceAll(r'\"', '"')
        .replaceAll(r'\\', r'\')
        .replaceAllMapped(
          RegExp(r'\\u([0-9a-fA-F]{4})'),
          (e) => String.fromCharCode(int.parse(e.group(1)!, radix: 16)),
        );
    var p = unescape(m.group(1)!);
    final a = int.parse(m.group(2)!);
    final c = int.parse(m.group(3)!);
    final k = unescape(m.group(4)!).split('|');
    String token(int i) {
      const digits =
          '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
      if (i == 0) return '0';
      var s = '';
      var n = i;
      while (n > 0) {
        s = digits[n % a] + s;
        n ~/= a;
      }
      return s;
    }

    for (var i = c - 1; i >= 0; i--) {
      if (i < k.length && k[i].isNotEmpty) {
        p = p.replaceAll(RegExp(r'\b' + RegExp.escape(token(i)) + r'\b'), k[i]);
      }
    }
    return p;
  }

  // ---- Added 2026-12-20: pornone / fpo / thepornbang /
  // ---- allpornstream / feettube (methods verified, see notes) ----

  /// pornone: only s{NNN}.pornone.com/vid2/ signed mp4s matching the
  /// video id; gallery.vcmdiawe.com ad clips and LIVE cards rejected.
  /// Playback probe-verified; token+expiry in path, extract fresh.
  static Future<Resolved?> _pornone(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
      desktopUa: true,
    );
    if (page == null) return null;
    final id = RegExp(
      r'/(\d+)/?$',
    ).firstMatch(Uri.parse(pageUrl).path)?.group(1);
    final out = <StreamCandidate>[];
    final seen = <String>{};
    for (final m in RegExp(
      r'''https://s\d+\.pornone\.com/vid2/[^"'\s]+\.mp4[^"'\s]*''',
    ).allMatches(page.body.replaceAll(r'\/', '/'))) {
      final u = m.group(0)!.replaceAll('&amp;', '&');
      if (!seen.add(u)) continue;
      if (id != null && !u.contains('/$id/') && !u.contains('/${id}_')) {
        continue;
      }
      final h = RegExp(r'_(\d+)x(\d+)_\d+k\.mp4').firstMatch(u);
      final height = h == null ? 0 : int.parse(h.group(2)!);
      out.add(
        StreamCandidate(
          u,
          'pornone:$id',
          height > 0 ? '${height}p' : _label(u),
          0,
          referer: pageUrl,
        ),
      );
    }
    if (out.isEmpty) return null;
    return Resolved(_sorted(out), null, ttl: const Duration(minutes: 20));
  }

  /// fpo.xxx / thepornbang (KVS): ONLY flashvars video_url /
  /// video_alt_url(_hd) are streams. Related-video _preview.mp4,
  /// VAST/preroll and screenshot links are rejected. Tokens are
  /// IP-bound; extraction+playback share the phone connection.
  static Future<Resolved?> _kvsFlashvars(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (page == null) return null;
    final body = page.body.replaceAll(r'\/', '/');
    final out = <StreamCandidate>[];
    final seen = <String>{};
    for (final key in ['video_alt_url2', 'video_alt_url', 'video_url']) {
      for (final m in RegExp(
        "$key\\s*[:=]\\s*['\"]([^'\"]+)['\"]",
      ).allMatches(body)) {
        var u = m.group(1)!.replaceAll('&amp;', '&').trim();
        if (u.startsWith('//')) u = 'https:$u';
        if (u.startsWith('/')) {
          u = Uri.parse(pageUrl).resolve(u).toString();
        }
        final l = u.toLowerCase();
        if (!u.startsWith('http') || _isAd(u)) continue;
        if (l.contains('_preview') || l.contains('vast')) continue;
        if (!l.contains('get_file') &&
            !l.contains('get_stream') &&
            !l.contains('.mp4')) {
          continue;
        }
        if (!seen.add(u)) continue;
        var label = _label(u);
        if (label == 'Original' && key != 'video_url') label = '720p';
        if (label == 'Original') label = 'SD';
        out.add(
          StreamCandidate(
            u,
            'kvs:$pageUrl',
            label,
            0,
            referer: pageUrl,
            progressive: true,
          ),
        );
      }
    }
    if (out.isEmpty) return null;
    return Resolved(_sorted(out), null, ttl: const Duration(minutes: 10));
  }

  /// allpornstream: mirrors in the Next.js RSC payload as
  /// double-escaped embed_url + hosting_provider. Preference
  /// mixdrop > streamtape > filemoon. Doodstream-only posts are
  /// filtered out at search time (ApsMirrorFilter) and never shown;
  /// we do not bypass its Cloudflare. A preview mp4 is never
  /// returned.
  static Future<Resolved?> _allPornStream(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: pageUrl,
      timeout: const Duration(seconds: 12),
    );
    if (page == null) return null;
    final mirrors = apsMirrors(page.body);
    const rank = {'mixdrop': 0, 'streamtape': 1, 'filemoon': 2};
    final ordered =
        mirrors.entries.where((e) => rank.containsKey(e.value)).toList()
          ..sort((a, b) => rank[a.value]!.compareTo(rank[b.value]!));
    final out = <StreamCandidate>[];
    for (final e in ordered) {
      final c = switch (e.value) {
        'mixdrop' => await _mixdrop(e.key, pageUrl),
        'streamtape' => await _streamtape(e.key, pageUrl),
        _ => await _filemoon(e.key, pageUrl),
      };
      if (c != null) out.add(c);
    }
    if (out.isEmpty) return null;
    return Resolved(out, null, ttl: const Duration(minutes: 10));
  }

  /// Parse RSC mirrors: embed URL -> provider (testable).
  static Map<String, String> apsMirrors(String body) {
    final flat = body
        .replaceAll(r'\\"', '"')
        .replaceAll(r'\"', '"')
        .replaceAll(r'\/', '/');
    final mirrors = <String, String>{};
    final re = RegExp(
      r'"embed_url"\s*:\s*"(https?://[^"]+/e/[^"]+)"'
      r'(?:[^}]{0,200}?"hosting_provider"\s*:\s*"([^"]+)")?',
    );
    for (final m in re.allMatches(flat)) {
      final embed = m.group(1)!;
      var provider = (m.group(2) ?? '').toLowerCase();
      if (provider.isEmpty) {
        final host = Uri.tryParse(embed)?.host ?? '';
        provider = host.contains('mixdrp') || host.contains('mxdrop')
            ? 'mixdrop'
            : host.contains('streamtape')
            ? 'streamtape'
            : host.contains('filemoon') || host.contains('vidhide')
            ? 'filemoon'
            : host.contains('dood')
            ? 'doodstream'
            : 'other';
      }
      mirrors.putIfAbsent(embed, () => provider);
    }
    return mirrors;
  }

  /// Mixdrop embed (mixdrp.click -> mxdrop.st): packed JS unpacks to
  /// MDCore.wurl signed mp4. IP-bound: same connection as playback.
  static Future<StreamCandidate?> _mixdrop(String embed, String referer) async {
    final page = await get(
      embed,
      referer: referer,
      timeout: const Duration(seconds: 12),
    );
    if (page == null) return null;
    final text = unpackDeanEdwards(page.body) ?? page.body;
    final m =
        RegExp(r'''MDCore\.wurl\s*=\s*"([^"]+)"''').firstMatch(text) ??
        RegExp(r'''wurl\s*=\s*"([^"]+\.mp4[^"]*)"''').firstMatch(text);
    if (m == null) return null;
    var u = m.group(1)!;
    if (u.startsWith('//')) u = 'https:$u';
    if (!u.startsWith('http') || _isAd(u)) return null;
    return StreamCandidate(u, 'aps:mixdrop', 'Original', 0, referer: embed);
  }

  /// Streamtape embed: the real get_video link is assembled by JS
  /// into #botlink via substring(); static divs are decoy tokens.
  static Future<StreamCandidate?> _streamtape(
    String embed,
    String referer,
  ) async {
    final page = await get(
      embed,
      referer: referer,
      timeout: const Duration(seconds: 12),
    );
    if (page == null) return null;
    final u = streamtapeUrl(page.body);
    if (u == null) return null;
    return StreamCandidate(
      u,
      'aps:streamtape',
      'Original',
      1,
      referer: embed,
      progressive: true,
    );
  }

  /// Evaluate the #botlink JS assembly exactly (testable).
  static String? streamtapeUrl(String html) {
    final bm = RegExp(
      r"""getElementById\('botlink'\)\.innerHTML\s*=\s*['"]([^'"]*)['"]\s*\+\s*(?:''\+\s*)?\('([^']*)'\)((?:\.substring\(\d+\))*)""",
    ).firstMatch(html);
    if (bm != null) {
      var rest = bm.group(2)!;
      for (final n in RegExp(r'substring\((\d+)\)').allMatches(bm.group(3)!)) {
        final cut = int.parse(n.group(1)!);
        if (cut < rest.length) rest = rest.substring(cut);
      }
      var u = bm.group(1)! + rest;
      if (u.startsWith('//')) u = 'https:$u';
      if (u.contains('get_video') && u.contains('token=')) {
        if (!u.contains('stream=1')) u = '$u&stream=1';
        return u;
      }
    }
    return null;
  }

  /// Filemoon/Vidhide family: packed JW config file: m3u8.
  static Future<StreamCandidate?> _filemoon(
    String embed,
    String referer,
  ) async {
    final page = await get(
      embed,
      referer: referer,
      timeout: const Duration(seconds: 12),
    );
    if (page == null) return null;
    final text = unpackDeanEdwards(page.body) ?? page.body;
    final m =
        RegExp(r'''file\s*:\s*"([^"]+\.m3u8[^"]*)"''').firstMatch(text) ??
        RegExp(r'''sources:\[\{file:"([^"]+)"''').firstMatch(text);
    if (m == null) return null;
    var u = m.group(1)!;
    if (u.startsWith('//')) u = 'https:$u';
    if (!u.startsWith('http') || _isAd(u)) return null;
    return StreamCandidate(
      u,
      'aps:filemoon',
      _label(u),
      2,
      referer: embed,
      hls: u.contains('.m3u8'),
    );
  }

  /// feettube / xtremestream. Route A (newer player): xs1.php plain
  /// HLS variants. Route B (older): proto_api token (IP-bound) +
  /// AES-128 key + XOR manifest; encrypted CDN segments are served
  /// decrypted through a loopback HLS proxy (see _FeetProxy).
  static Future<Resolved?> _feettube(String pageUrl) async {
    final page = await get(
      pageUrl,
      referer: 'https://feettube.net/',
      timeout: const Duration(seconds: 12),
    );
    if (page == null) return null;
    // Host census 2026-12-21: pervl6-11, j2, xporn (13/64 non-pervl
    // were invisible). Anchored to the player path so tracker hosts
    // (ccu./redirect.) can never match.
    final m = RegExp(
      r'((?:pervl\d+|j\d+|xporn)\.xtremestream\.xyz)/player/index\.php\?data=([0-9a-f]{32})',
    ).firstMatch(page.body);
    if (m == null) return null;
    final host = m.group(1)!, vid = m.group(2)!;
    final player = 'https://$host/player/index.php?data=$vid';
    // Route A: plain HLS master with quality variants.
    final master = await get(
      'https://$host/player/xs1.php?data=$vid',
      referer: player,
      timeout: const Duration(seconds: 10),
    );
    if (master != null && master.body.contains('#EXTM3U')) {
      final out = <StreamCandidate>[];
      final lines = master.body.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final res = RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(lines[i]);
        if (res == null) continue;
        for (var k = i + 1; k < lines.length; k++) {
          final line = lines[k].trim();
          if (line.isEmpty || line.startsWith('#')) continue;
          out.add(
            StreamCandidate(
              Uri.parse(player).resolve(line).toString(),
              'feettube:$vid',
              '${res.group(1)}p',
              0,
              referer: player,
              hls: true,
            ),
          );
          break;
        }
      }
      if (out.isNotEmpty && await _xs1SegmentOk(out.first.url, player)) {
        return Resolved(_sorted(out), null, ttl: const Duration(minutes: 20));
      }
      // j2/pervl7-9 serve xs1 playlists whose segments 404; those
      // are route-B (encrypted) hosts — fall through, never return
      // a playlist that cannot play (live 2026-12-21).
    }
    // Route B: token + key + manifest, same client/connection.
    final playerPage = await get(
      player,
      referer: pageUrl,
      timeout: const Duration(seconds: 10),
    );
    if (playerPage == null) return null;
    // Live call is XSFTK.boot("{vid}", "{token}", player) — the old
    // regex demanded the closing paren and never matched.
    final tm = RegExp(
      r'XSFTK\.boot\("([0-9a-f]{32})",\s*"([^"]+)"',
    ).firstMatch(playerPage.body);
    if (tm == null) return null;
    final token = tm.group(2)!;
    const hdr = {'X-XS-P': '1'};
    final key = await getBytes(
      'https://$host/player/proto_api.php?data=$vid&op=key&vt=$token',
      referer: player,
      extraHeaders: hdr,
    );
    final encManifest = await getBytes(
      'https://$host/player/proto_api.php?data=$vid&op=manifest&vt=$token',
      referer: player,
      extraHeaders: hdr,
    );
    if (key == null || key.length != 16 || encManifest == null) return null;
    final manifest = feetManifest(encManifest, vid, token);
    if (manifest == null) return null;
    final cdns = [for (final c in (manifest['cdn'] as List? ?? const [])) '$c'];
    if (cdns.isEmpty) return null;
    final out = <StreamCandidate>[];
    for (final e in manifest.entries) {
      final q = int.tryParse(e.key);
      final info = e.value;
      if (q == null || info is! Map) continue;
      final n = (info['n'] as num?)?.toInt() ?? 0;
      if (n <= 0) continue;
      final durs = [
        for (final d in (info['durs'] as List? ?? const []))
          (d as num).toDouble(),
      ];
      final url = await _FeetProxy.register(
        vid: vid,
        quality: q,
        key: key,
        cdns: cdns,
        segments: n,
        durations: durs,
        referer: player,
      );
      if (url != null) {
        out.add(
          StreamCandidate(
            url,
            'feettube:$vid',
            '${q}p',
            0,
            referer: player,
            hls: true,
          ),
        );
      }
    }
    if (out.isEmpty) return null;
    return Resolved(_sorted(out), null, ttl: const Duration(minutes: 20));
  }

  /// Route-A acceptance: variant playlist's first segment must
  /// probe as real TS/video, not just the master listing variants.
  static Future<bool> _xs1SegmentOk(String variantUrl, String referer) async {
    final variant = await get(
      variantUrl,
      referer: referer,
      timeout: const Duration(seconds: 10),
    );
    if (variant == null || !variant.body.contains('#EXTM3U')) return false;
    for (final line in variant.body.split('\n')) {
      final seg = line.trim();
      if (seg.isEmpty || seg.startsWith('#')) continue;
      final url = Uri.parse(variantUrl).resolve(seg).toString();
      final p = await probe(url, referer);
      return p.ok;
    }
    return false;
  }

  /// Manifest decrypt: XOR with repeating SHA256("M|{vid}|{token}").
  static Map<String, dynamic>? feetManifest(
    List<int> encrypted,
    String vid,
    String token,
  ) {
    try {
      final mask = crypto.sha256.convert(utf8.encode('M|$vid|$token')).bytes;
      final plain = [
        for (var i = 0; i < encrypted.length; i++) encrypted[i] ^ mask[i % 32],
      ];
      final j = jsonDecode(utf8.decode(plain));
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    }
  }

  /// AES-128-CBC segment decrypt, IV = segment index big-endian.
  static Uint8List feetSegment(List<int> data, List<int> key, int index) {
    final iv = Uint8List(16);
    var n = index;
    for (var i = 15; i >= 0 && n > 0; i--) {
      iv[i] = n & 0xff;
      n >>= 8;
    }
    final aes = enc.Encrypter(
      enc.AES(enc.Key(Uint8List.fromList(key)), mode: enc.AESMode.cbc),
    );
    return Uint8List.fromList(
      aes.decryptBytes(enc.Encrypted(Uint8List.fromList(data)), iv: enc.IV(iv)),
    );
  }

  static Future<List<StreamCandidate>> _probeBatch(
    List<StreamCandidate> batch,
    String pageUrl,
    int expectedSeconds,
  ) async {
    final probes = await Future.wait(
      batch.map((c) => probe(c.url, c.referer.isEmpty ? pageUrl : c.referer)),
    );
    final valid = <StreamCandidate>[];
    for (var i = 0; i < batch.length; i++) {
      final p = probes[i];
      if (!p.ok) continue;
      if (expectedSeconds >= 180 && p.bytes > 0 && p.bytes < 3 * 1024 * 1024) {
        continue;
      }
      final fmt = detectStreamFormat(
        batch[i].url,
        contentType: p.type,
        head: p.head,
      );
      valid.add(
        batch[i].copyWith(
          hls: batch[i].hls || fmt == StreamFormat.hls,
          progressive: batch[i].progressive || fmt == StreamFormat.progressive,
        ),
      );
    }
    return valid;
  }
}

/// Loopback HLS proxy for feettube AES segments: serves a playlist
/// whose segments are fetched from the CDN (direct route, no sign
/// needed) and AES-128-CBC decrypted on the fly. AVPlayer and the
/// downloader only ever see plain MPEG-TS on 127.0.0.1.
abstract final class _FeetProxy {
  static HttpServer? _server;
  static int _activeSegments = 0;
  static final List<Completer<void>> _segmentWaiters = [];

  /// At most 2 segments buffered/decrypted at once (RAM bound);
  /// AVPlayer prefetches aggressively and each segment is MBs.
  static Future<void> _acquireSegment() async {
    if (_activeSegments < 2) {
      _activeSegments++;
      return;
    }
    final c = Completer<void>();
    _segmentWaiters.add(c);
    await c.future;
  }

  static void _releaseSegment() {
    if (_segmentWaiters.isNotEmpty) {
      _segmentWaiters.removeAt(0).complete();
    } else {
      _activeSegments--;
    }
  }
  static final Map<String, _FeetSession> _sessions = {};
  static int _seq = 0;

  static Future<String?> register({
    required String vid,
    required int quality,
    required List<int> key,
    required List<String> cdns,
    required int segments,
    required List<double> durations,
    required String referer,
  }) async {
    try {
      _server ??= await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
        ..listen(_handle);
    } catch (_) {
      return null;
    }
    final id = '${_seq++}';
    _sessions[id] = _FeetSession(
      vid: vid,
      quality: quality,
      key: key,
      cdns: cdns,
      segments: segments,
      durations: durations,
      referer: referer,
    );
    while (_sessions.length > 8) {
      _sessions.remove(_sessions.keys.first);
    }
    return 'http://127.0.0.1:${_server!.port}/feet/$id/index.m3u8';
  }

  static Future<void> _handle(HttpRequest req) async {
    final parts = req.uri.pathSegments;
    final session = parts.length >= 3 ? _sessions[parts[1]] : null;
    if (session == null) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    if (parts[2] == 'index.m3u8') {
      final b = StringBuffer()
        ..writeln('#EXTM3U')
        ..writeln('#EXT-X-VERSION:3')
        ..writeln('#EXT-X-TARGETDURATION:10')
        ..writeln('#EXT-X-MEDIA-SEQUENCE:0')
        ..writeln('#EXT-X-PLAYLIST-TYPE:VOD');
      for (var i = 0; i < session.segments; i++) {
        final d = i < session.durations.length ? session.durations[i] : 3.0;
        b
          ..writeln('#EXTINF:${d.toStringAsFixed(3)},')
          ..writeln('seg$i.ts');
      }
      b.writeln('#EXT-X-ENDLIST');
      req.response.headers.contentType = ContentType(
        'application',
        'vnd.apple.mpegurl',
      );
      req.response.write(b.toString());
      await req.response.close();
      return;
    }
    final seg = RegExp(r'seg(\d+)\.ts').firstMatch(parts[2]);
    if (seg == null) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    final i = int.parse(seg.group(1)!);
    await _acquireSegment();
    try {
      await _serveSegment(req, session, i);
    } finally {
      _releaseSegment();
    }
  }

  static Future<void> _serveSegment(
    HttpRequest req,
    _FeetSession session,
    int i,
  ) async {
    final cdn = session.cdns[i % session.cdns.length];
    final raw = await getBytes(
      'https://$cdn/cdn/down/${session.vid}/${session.quality}_enc/'
      '${session.quality}$i.html',
      referer: session.referer,
      timeout: const Duration(seconds: 20),
    );
    if (raw == null) {
      req.response.statusCode = HttpStatus.badGateway;
      await req.response.close();
      return;
    }
    try {
      final plain = Streams.feetSegment(raw, session.key, i);
      req.response.headers.contentType = ContentType('video', 'mp2t');
      req.response.add(plain);
    } catch (_) {
      req.response.statusCode = HttpStatus.badGateway;
    }
    await req.response.close();
  }
}

class _FeetSession {
  final String vid;
  final int quality;
  final List<int> key;
  final List<String> cdns;
  final int segments;
  final List<double> durations;
  final String referer;
  const _FeetSession({
    required this.vid,
    required this.quality,
    required this.key,
    required this.cdns,
    required this.segments,
    required this.durations,
    required this.referer,
  });
}
