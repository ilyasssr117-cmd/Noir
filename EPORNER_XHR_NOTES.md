# Eporner XHR hash — investigation notes (2026-12-19)

Status: stored + verified only. NOT applied to the app, per user instruction
(«خزنو عندك وتاكد ولكن متطبقوش تنقلب كلشي»).

## Where the hash comes from

Two values are involved:

1. **Page hash (32 hex chars)** — embedded server-side in the video page HTML
   inline player config, right next to the vid:
   `EP.video.player.vid = '<vid>'; EP.video.player.hash = '<32 hex>';`
   Regex: `hash\s*[:=]\s*["']([\da-f]{32})`
   It is per-video and stable across requests/sessions (same value on repeat
   fetches with a fresh cookie jar). Cookies (EPRNS, PHPSESSID) are set by the
   page but the hash itself is in the HTML, not a cookie.

2. **XHR hash (derived)** — computed client-side in the player bundle
   `https://static-ca-cdn.eporner.com/vjs/vjs858.js` (module with
   `xhrVideoUrl:"/xhr/video/"`). Exact code found in the bundle:

   ```js
   hash: (r = n.hash,
     !(!r || 32 !== r.length) &&
     parseInt(r.substring(0,8),16).toString(36) +
     parseInt(r.substring(8,16),16).toString(36) +
     parseInt(r.substring(16,24),16).toString(36) +
     parseInt(r.substring(24,32),16).toString(36))
   ```

   i.e. split the 32-hex page hash into four 8-hex chunks, parse each as a
   hex integer, encode base36, concatenate (no padding, variable length).

## Verification (real requests, 2026-12-19 ~18:27-18:35 UTC)

User's video `sEbKam3zWsH`:
- Page `EP.video.player.hash = 'a3819e224d15c6fb3227c0b9c4f846b9'`
- Derived = `19d7vvmldzbp7dwzjcp1inh5tl` — exactly the hash in the user's
  captured XHR URL. Algorithm confirmed.

Three other videos (from eporner search API), page -> derived -> XHR:
- `12s7GtaPWYu`: page hash `1e9eea6734008a2e3db3f5b6886aa018`,
  derived `8hv1ifeffn72h4c0ja11umjvc`, XHR 200 available=true,
  duration 6943, mp4 1080p/720p/480p/360p/240p.
- `eBwvwFqTqpz`: page hash `acc4adb6a58bda8c0508fbf7c12ab076`,
  derived `1bxqfg619xlg981eal871hlhlkm`, XHR 200 available=true,
  duration 1314, mp4 720p/480p/360p/240p.
- `ZyCSvcwMazm`: page hash `9c5619ad1eb0d1fddf59e6d2a2e43fce`,
  derived `17dllm58ik6wt1pyzqhe1972u32`, XHR 200 available=true,
  duration 788, mp4 480p/360p/240p.

XHR params used for verification (minimal set works):
`?hash={derived}&device=generic&domain=www.eporner.com&fallback=false`
with page Referer. Response sources.mp4 only in this variant; the user's
browser params (pixelRatio/playerWidth/playerHeight/embed/supportedFormats=
hls,dash,vp9,mp4) additionally returned sources.hls.auto.

MP4 probe: Range `bytes=0-1023` on the 480p src -> 206 video/mp4,
Content-Range `bytes 0-1023/161705186`, ftypisom header. Works with page
Referer and with no Referer.

## Negative tests

- Derived hash of video A reused on video B -> 200 JSON,
  `available:false`, message "Authorization failed. Try to reload page."
  (still contains a sources.mp4 stub — must check `available`, not just
  presence of sources.)
- Raw 32-hex page hash sent instead of derived -> same authorization failure.
- Empty hash -> same authorization failure.

## Limitations / notes for later Dart implementation

- Signed CDN mp4 URLs expire ~2 hours after the XHR call (expiry epoch is in
  the URL path `/{expiry}_{ip}_{n}/`); re-resolve instead of caching long.
  Page hash itself appears stable, so re-deriving is cheap: one page fetch +
  one XHR per play.
- Always check `available == true` before trusting `sources`.
- Quality labels are keys like `1080p HD`, `720p HD`, `480p` — parse the
  leading integer for height.
- Dart sketch (not applied):
  ```dart
  String epornerDerivedHash(String h) => [
    for (var i = 0; i < 32; i += 8)
      int.parse(h.substring(i, i + 8), radix: 16).toRadixString(36),
  ].join();
  ```
- Search side was already verified earlier (API v2 search); eporner was
  removed from NOIR only because playback extraction failed. This mechanism
  is the missing per-site method, pending user's go-ahead to apply.
