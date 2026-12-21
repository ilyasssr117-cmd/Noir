import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

const kUA =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';

/// Desktop UA for sources that serve fewer cards to mobile (pornone).
const kDesktopUA =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

/// Scoped cookie jar (RFC 6265 subset). Many CDNs bind the stream
/// URL to the session cookie set by the search/watch page: without it
/// the same URL 403s, with it the Range request returns 206
/// (measured). Dart http keeps no jar, so we capture Set-Cookie and
/// replay it ONLY inside its declared scope: Domain (host-only when
/// absent; a Domain attribute that does not domain-match the origin
/// is rejected), Path, Secure (https only) and Expires/Max-Age.
/// A cookie set by a subdomain is never sent to its parent unless
/// its Domain attribute says so.
class _Cookie {
  _Cookie(this.name, this.value, this.domain, this.hostOnly, this.path,
      this.secure, this.expires);
  final String name;
  final String value;
  final String domain;
  final bool hostOnly;
  final String path;
  final bool secure;
  final DateTime? expires;
  bool get expired =>
      expires != null && !expires!.isAfter(DateTime.now());
}

final List<_Cookie> _jar = [];

bool _domainMatches(String host, String domain) =>
    host == domain || host.endsWith('.$domain');

bool _pathMatches(String requestPath, String cookiePath) {
  final p = requestPath.isEmpty ? '/' : requestPath;
  if (p == cookiePath) return true;
  if (!p.startsWith(cookiePath)) return false;
  return cookiePath.endsWith('/') || p[cookiePath.length] == '/';
}

String _defaultPath(String uriPath) {
  if (!uriPath.startsWith('/')) return '/';
  final i = uriPath.lastIndexOf('/');
  return i <= 0 ? '/' : uriPath.substring(0, i);
}

void _captureCookies(String url, Map<String, String> respHeaders) {
  final raw = respHeaders['set-cookie'];
  if (raw == null || raw.isEmpty) return;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return;
  final originHost = uri.host.toLowerCase();
  // Joined header: cookies are separated by a comma that precedes a
  // token followed by '='; the comma inside Expires= does not.
  for (final part in raw.split(RegExp(r',\s*(?=[A-Za-z0-9_\-\.]+=)'))) {
    final segs = part.split(';');
    final first = segs.first.trim();
    final eq = first.indexOf('=');
    if (eq <= 0) continue;
    final name = first.substring(0, eq).trim();
    final value = first.substring(eq + 1).trim();
    var domain = originHost;
    var hostOnly = true;
    var path = _defaultPath(uri.path);
    var secure = false;
    DateTime? expires;
    var reject = false;
    for (final seg in segs.skip(1)) {
      final a = seg.trim();
      final i = a.indexOf('=');
      final k = (i < 0 ? a : a.substring(0, i)).trim().toLowerCase();
      final v = i < 0 ? '' : a.substring(i + 1).trim();
      switch (k) {
        case 'domain':
          var d = v.toLowerCase();
          if (d.startsWith('.')) d = d.substring(1);
          // RFC 6265: ignore a Domain the origin does not match.
          if (d.isEmpty || !_domainMatches(originHost, d)) {
            reject = true;
          } else {
            domain = d;
            hostOnly = false;
          }
        case 'path':
          if (v.startsWith('/')) path = v;
        case 'secure':
          secure = true;
        case 'max-age':
          final secs = int.tryParse(v);
          if (secs != null) {
            expires = DateTime.now().add(Duration(seconds: secs));
          }
        case 'expires':
          if (expires == null) {
            try {
              expires = HttpDate.parse(v);
            } catch (_) {}
          }
      }
    }
    if (reject) continue;
    _jar.removeWhere(
        (c) => c.name == name && c.domain == domain && c.path == path);
    final cookie =
        _Cookie(name, value, domain, hostOnly, path, secure, expires);
    if (!cookie.expired) _jar.add(cookie);
  }
}

/// Test seam: seed the jar as if [url] had sent Set-Cookie.
void storeCookiesForTest(String url, String setCookie) =>
    _captureCookies(url, {'set-cookie': setCookie});

/// Test seam: empty the jar between cases.
void clearCookiesForTest() => _jar.clear();

String? cookieHeaderFor(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  _jar.removeWhere((c) => c.expired);
  final pairs = <String, String>{};
  // Longer paths first so a more specific cookie wins a name clash.
  final sorted = [..._jar]
    ..sort((a, b) => b.path.length.compareTo(a.path.length));
  for (final c in sorted) {
    final hostOk =
        c.hostOnly ? host == c.domain : _domainMatches(host, c.domain);
    if (!hostOk) continue;
    if (c.secure && uri.scheme.toLowerCase() != 'https') continue;
    if (!_pathMatches(uri.path, c.path)) continue;
    pairs.putIfAbsent(c.name, () => c.value);
  }
  if (pairs.isEmpty) return null;
  return pairs.entries.map((e) => '${e.key}=${e.value}').join('; ');
}

/// Referer is ALWAYS sent. Cookies are scoped to [forUrl] only,
/// unless [sessionCookies] is set: stream CDNs (watchporn/zload,
/// measured) demand the watch page's own session cookies on a
/// different CDN host, so playback/download/probe opt in explicitly
/// for the page that issued the stream URL. Nothing else merges jars.
Map<String, String> headers(
  String referer, {
  String? forUrl,
  bool desktopUa = false,
  bool sessionCookies = false,
}) {
  final jars = <String>{
    if (forUrl != null && cookieHeaderFor(forUrl) != null)
      cookieHeaderFor(forUrl)!,
    if (sessionCookies && cookieHeaderFor(referer) != null)
      cookieHeaderFor(referer)!,
  };
  final cookie = jars.isEmpty ? null : jars.join('; ');
  final refUri = Uri.tryParse(referer);
  return {
    'User-Agent': desktopUa ? kDesktopUA : kUA,
    'Referer': referer.isEmpty ? 'https://www.google.com/' : referer,
    // VXTUBE streamHeaders sends Origin alongside Referer; the KVS
    // tube family (x-fetish/x-tg/x-x-x) expects it on get_file.
    if (refUri != null && refUri.host.isNotEmpty) 'Origin': refUri.origin,
    'Accept': 'text/html,application/xhtml+xml,application/json,*/*',
    'Accept-Language': 'en-US,en;q=0.9',
    if (cookie != null) 'Cookie': cookie,
  };
}

/// Structured internal diagnostics (never shown in UI, source names
/// never displayed): stage + error category + HTTP status only.
/// URLs, cookies and tokens are never recorded.
abstract final class Diag {
  static final List<String> _log = [];
  static List<String> get log => List.unmodifiable(_log);
  static void note(String stage, Object error, {int? status}) {
    final kind = error.runtimeType.toString();
    _log.add('$stage $kind${status == null ? '' : ' http=$status'}');
    if (_log.length > 100) _log.removeAt(0);
  }

  static void clearForTest() => _log.clear();
}

/// Instrumentation: how many real network requests left the app, by
/// kind. Tests assert rebuilds/ticks add zero.
abstract final class NetStats {
  static int pageGets = 0;
  static int probes = 0;
  static void reset() {
    pageGets = 0;
    probes = 0;
  }
}

/// One shared client: connections are kept alive and reused, so repeated
/// requests to the same host skip the TCP/TLS handshake.
final http.Client _client = http.Client();

/// Limits simultaneous page loads. Dozens of sockets at once slow every
/// request down and spike memory; a small pool finishes sooner.
class _Gate {
  _Gate(this.max);
  final int max;
  int _active = 0;
  final _waiting = <Completer<void>>[];

  Future<void> acquire() async {
    if (_active < max) {
      _active++;
      return;
    }
    final c = Completer<void>();
    _waiting.add(c);
    await c.future; // slot is handed over by release()
  }

  void release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else {
      _active--;
    }
  }
}

final _pageGate = _Gate(10);

/// Largest page body we read. Search pages never need more, and cutting
/// here bounds memory and parse time.
const _maxBody = 1500 * 1024;

Future<http.Response?> get(
  String url, {
  String referer = '',
  Duration timeout = const Duration(seconds: 6),
  int maxBytes = _maxBody,
  bool Function()? cancelled,
  bool desktopUa = false,
  Map<String, String> extraHeaders = const {},
}) async {
  await _pageGate.acquire();
  try {
    if (cancelled?.call() ?? false) return null;
    NetStats.pageGets++;
    final req = http.Request('GET', Uri.parse(url))
      ..headers.addAll({
        ...headers(
          referer.isEmpty ? url : referer,
          forUrl: url,
          desktopUa: desktopUa,
        ),
        ...extraHeaders,
      });
    final resp = await _client.send(req).timeout(timeout);
    _captureCookies(url, resp.headers);
    if (resp.statusCode < 200 || resp.statusCode >= 400) {
      await resp.stream.drain<void>().catchError((_) {});
      return null;
    }
    final out = BytesBuilder(copy: false);
    await for (final chunk in resp.stream.timeout(timeout)) {
      out.add(chunk);
      if (out.length >= maxBytes) break;
    }
    final body = utf8.decode(out.takeBytes(), allowMalformed: true);
    return http.Response(body, resp.statusCode, headers: resp.headers);
  } catch (e) {
    Diag.note('net.get', e);
    return null;
  } finally {
    _pageGate.release();
  }
}

/// POST a JSON body (per-site player APIs: leakporner kau, vidara).
/// Same gate, cookie jar and referer rules as [get].
Future<http.Response?> postJson(
  String url,
  Map<String, dynamic> body, {
  String referer = '',
  Map<String, String> extraHeaders = const {},
  Duration timeout = const Duration(seconds: 10),
}) async {
  await _pageGate.acquire();
  try {
    NetStats.pageGets++;
    final req = http.Request('POST', Uri.parse(url))
      ..headers.addAll({
        ...headers(referer.isEmpty ? url : referer, forUrl: url),
        'Content-Type': 'application/json',
        ...extraHeaders,
      })
      ..body = jsonEncode(body);
    final resp = await _client.send(req).timeout(timeout);
    _captureCookies(url, resp.headers);
    final out = BytesBuilder(copy: false);
    await for (final chunk in resp.stream.timeout(timeout)) {
      out.add(chunk);
      if (out.length >= _maxBody) break;
    }
    if (resp.statusCode < 200 || resp.statusCode >= 400) return null;
    return http.Response(
      utf8.decode(out.takeBytes(), allowMalformed: true),
      resp.statusCode,
      headers: resp.headers,
    );
  } catch (e) {
    Diag.note('net.get', e);
    return null;
  } finally {
    _pageGate.release();
  }
}

/// Validate a stream URL without downloading it: HEAD first, then a
/// 1-byte Range GET. Returns (ok, contentType, totalBytes).
typedef ProbeResult = ({bool ok, String type, int bytes, List<int> head});
final Map<String, ProbeResult> _probeCache = {};
final Map<String, Future<ProbeResult>> _probeFlight = {};

/// Probe results are cached and in-flight probes deduped: the same
/// stream URL is never re-requested by probing (Reqable showed the
/// final URL hit 10+ times; probing + init + retries stacked up).
/// Retry after a real playback failure must not reuse probe verdicts
/// from the failed attempt.
int _probeGen = 0;

/// Invalidate cached AND in-flight probes: a Retry after expiry must
/// not join a probe started before invalidation, and that probe's
/// verdict must not repopulate the cache afterwards.
void clearProbeCache() {
  _probeGen++;
  _probeCache.clear();
  _probeFlight.clear();
}

Future<ProbeResult> probe(String url, String referer) {
  final hit = _probeCache[url];
  if (hit != null) return Future.value(hit);
  final gen = _probeGen;
  late final Future<ProbeResult> flight;
  flight = () async {
    try {
      final r = await _probe(url, referer);
      if (gen == _probeGen) {
        _probeCache[url] = r;
        if (_probeCache.length > 200) {
          _probeCache.remove(_probeCache.keys.first);
        }
      }
      return r;
    } finally {
      if (identical(_probeFlight[url], flight)) _probeFlight.remove(url);
    }
  }();
  _probeFlight[url] = flight;
  return flight;
}

Future<ProbeResult> _probe(String url, String referer) async {
  NetStats.probes++;
  final h = headers(referer, forUrl: url, sessionCookies: true);
  try {
    final r = await _client
        .head(Uri.parse(url), headers: h)
        .timeout(const Duration(seconds: 6));
    _captureCookies(url, r.headers);
    final type = (r.headers['content-type'] ?? '').toLowerCase();
    final len = int.tryParse(r.headers['content-length'] ?? '') ?? 0;
    final clearType = type.contains('mpegurl') || type.startsWith('video/');
    if (r.statusCode >= 200 && r.statusCode < 400 && clearType) {
      return (ok: true, type: type, bytes: len, head: const <int>[]);
    }
    if (r.statusCode == 403 || r.statusCode == 404 || r.statusCode == 410) {
      return (ok: false, type: type, bytes: 0, head: const <int>[]);
    }
    // No known source serves a real stream as image/* (disguised TS
    // arrives as text/html); a get_file placeholder GIF must fail
    // here, not fall through to the magic check ('G' == 0x47).
    if (type.startsWith('image/')) {
      return (ok: false, type: type, bytes: 0, head: const <int>[]);
    }
  } catch (_) {}
  try {
    final req = http.Request('GET', Uri.parse(url));
    // 512 bytes: enough for ftyp/#EXTM3U, image magics, and TS sync
    // at 0/188/376. bytes=0-0 made every magic check unreachable.
    req.headers.addAll({...h, 'Range': 'bytes=0-511'});
    final r = await _client.send(req).timeout(const Duration(seconds: 6));
    final type = (r.headers['content-type'] ?? '').toLowerCase();
    var total = 0;
    final range = r.headers['content-range'] ?? '';
    final m = RegExp(r'/(\d+)').firstMatch(range);
    if (m != null) total = int.parse(m.group(1)!);
    // Read only the first chunk (magic bytes for format detection),
    // then CANCEL: drain() on a server that ignores Range keeps the
    // connection downloading the whole file and the later cancel
    // shows up as 'connection shut down' churn competing with the
    // player's own requests on the same URL.
    final head = <int>[];
    final sub = r.stream.listen((chunk) {
      if (head.length < 512) head.addAll(chunk.take(512 - head.length));
    });
    try {
      await sub.asFuture<void>().timeout(const Duration(seconds: 3));
    } catch (_) {}
    await sub.cancel();
    final ok =
        (r.statusCode == 200 || r.statusCode == 206) &&
        !type.startsWith('image/') &&
        !_hasImageMagic(head) &&
        (_isVideoType(type, url) || _hasVideoMagic(head));
    return (ok: ok, type: type, bytes: total, head: head);
  } catch (_) {
    return (ok: false, type: '', bytes: 0, head: const <int>[]);
  }
}

bool _isVideoType(String type, String url) {
  if (type.contains('video/') ||
      type.contains('mpegurl') ||
      type.contains('octet-stream')) {
    return true;
  }
  // Some CDNs serve mp4 as text/plain; trust the extension then.
  if ((type.isEmpty || type.contains('text/plain')) &&
      RegExp(r'\.(mp4|m3u8|webm)(\?|$)').hasMatch(url.toLowerCase())) {
    return true;
  }
  return false;
}

/// Image magics (GIF/PNG/JPEG/WebP): placeholder/poster bodies that
/// must never probe as video. GIF starts 'GIF8' — its 'G' is 0x47,
/// the MPEG-TS sync byte, which false-accepted placeholders.
bool _hasImageMagic(List<int> head) {
  if (head.length >= 4 &&
      String.fromCharCodes(head.sublist(0, 4)) == 'GIF8') {
    return true;
  }
  if (head.length >= 4 &&
      head[0] == 0x89 &&
      head[1] == 0x50 &&
      head[2] == 0x4E &&
      head[3] == 0x47) {
    return true; // PNG
  }
  if (head.length >= 3 && head[0] == 0xFF && head[1] == 0xD8 && head[2] == 0xFF) {
    return true; // JPEG
  }
  if (head.length >= 12 &&
      String.fromCharCodes(head.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(head.sublist(8, 12)) == 'WEBP') {
    return true;
  }
  return false;
}

/// Magic bytes: mp4/mov 'ftyp' box at offset 4, HLS '#EXTM3U', or
/// MPEG-TS sync 0x47 at 0 AND 188 AND 376 (a lone first 0x47 also
/// matches 'G' of GIF/text bodies).
bool _hasVideoMagic(List<int> head) {
  if (head.length >= 8 && String.fromCharCodes(head.sublist(4, 8)) == 'ftyp') {
    return true;
  }
  if (head.length >= 7 &&
      String.fromCharCodes(head.sublist(0, 7)) == '#EXTM3U') {
    return true;
  }
  return head.length > 376 &&
      head[0] == 0x47 &&
      head[188] == 0x47 &&
      head[376] == 0x47;
}

/// Raw-bytes GET for binary player APIs (feettube AES key/manifest,
/// encrypted segments). Same gate, cookies and referer rules as [get];
/// returns null on non-2xx/3xx or error.
/// Hard cap for one binary response (AES segment / manifest / key).
/// A segment is seconds of video; anything past this is a hostile or
/// broken endpoint and must not balloon RAM before decryption.
const int kMaxSegmentBytes = 16 * 1024 * 1024;

Future<Uint8List?> getBytes(
  String url, {
  String referer = '',
  Duration timeout = const Duration(seconds: 15),
  Map<String, String> extraHeaders = const {},
  int maxBytes = kMaxSegmentBytes,
}) async {
  await _pageGate.acquire();
  try {
    NetStats.pageGets++;
    final req = http.Request('GET', Uri.parse(url))
      ..headers.addAll({
        ...headers(referer.isEmpty ? url : referer, forUrl: url),
        ...extraHeaders,
      });
    final resp = await _client.send(req).timeout(timeout);
    _captureCookies(url, resp.headers);
    if (resp.statusCode < 200 || resp.statusCode >= 400) {
      await resp.stream.drain<void>().catchError((_) {});
      return null;
    }
    final out = BytesBuilder(copy: false);
    await for (final chunk in resp.stream.timeout(timeout)) {
      out.add(chunk);
      if (out.length > maxBytes) {
        Diag.note('net.getBytes.oversize', StateError('segment too large'),
            status: resp.statusCode);
        return null;
      }
    }
    return out.takeBytes();
  } catch (e) {
    Diag.note('net.get', e);
    return null;
  } finally {
    _pageGate.release();
  }
}
