# feettube.net — NOIR acceptance check (2026-12-20)

Real requests from VM (curl, iPhone UA, Referer/cookies). App untouched.
Note: python urllib failed (proxy), curl works. Site is WordPress + Cloudflare, no block.

## What is special (user expectation confirmed)
- Specialized feet site: studio hierarchy (`/studio/loveherfilms/loveherfeet/`,
  `/studio/brazzers/hotandmean/`, footsiebabes, magicalfeet…), `/stars/{model}/`
  pages, rich tags, scene descriptions/excerpts, Relevanssi search.
- Studio page title: "LoveHerFeet Porn Videos - 465 Free Scenes".
- Archive cards carry quickview `data-embed` iframe directly in listing HTML.
- 64 cards per page (much denser than tubes).

## Conditions
1. **Search PASS (template)** — WordPress `https://feettube.net/?s={query}`
   - feet: 64 cards, relevant (LoveHerFeet titles)
   - milf: 62-64 cards, relevant
   - loveherfeet: 64 cards, all LoveHerFeet
2. **Thumbnail + duration PARTIAL**
   - Archive/studio cards: thumbnail 520x293 (`tube.perverzija.com/...jpg`)
     + duration `span.time_dur`, 64/64, all >>30s (7:43–01:16:18 sample).
   - **Search cards: thumbnail yes, NO duration** (blog layout, date+excerpt only).
     WP REST (`/wp-json/wp/v2/posts/{id}`) meta has no duration either.
     Workaround: use studio/tag/star archives for category feeds (duration present),
     or accept search cards without duration (violates NOIR rule as-is).
3. **Gibberish PASS** — `?s=zzxqwvkj` 200, 0 cards, "no results" marker.
4. **Pagination PASS**
   - Archive: `/studio/loveherfeet/page/2/` 64 cards, 0 overlap with page 1.
   - Search: `?s=feet&paged=2` 63 cards, 0 overlap.
   - Search card links carry `_rt`/`_rt_nonce` tracking params — strip query.
5. **Playback NOT VERIFIED — extraction hard**
   - Video page iframe: `https://pervl6.xtremestream.xyz/player/index.php?data={32hex}`
     (also in archive card `data-embed`, so no extra page fetch needed).
   - Player page 200 (4.6KB): Video.js + `XSFTK.boot(video_id, token, player)`,
     token format `{hex}.{expiry}`. No mp4/m3u8 in HTML.
   - `ftk_engine.js` (56KB) fully obfuscated; custom HLS loader via
     `https://xseg.invalid/?q=` (blob: playback, anti-dev script xsad.js).
     Stream URL not extractable by simple fetch; needs JS execution/deobfuscation.
   - This is NOT an IP-block failure (pages load fine here); it is obfuscation.
     User's vdl.py generic would likely fail too. Needs dedicated work
     (run engine in JS runtime / reverse segment loader) or WebView embed playback.
6. **Ads/traps** — VAST preroll in player (vastpro6, external ad tag),
   Discord widget iframe, PeeStream context links, ccu.xtremestream tracker.
   Never return ad/VAST URLs as stream. Thumbnail-preview VTT exists on player host.

## Verdict: WAITING
Catalog/search/pagination excellent and specialized (465 LoveHerFeet full scenes),
but two blockers vs NOIR rules: (a) search cards lack duration,
(b) playback stream not yet extractable (obfuscated xtremestream blob loader).
Next step if user wants: deobfuscate ftk_engine / test in JS runtime to find
playlist endpoint; duration via archive endpoints for feeds.

## Direct stream extraction — SOLVED (2026-12-20, second hunt)
Preview hash = video_id itself (`/player/video_preview/{vid}_preview.mp4`,
163KB mp4; same 32hex as iframe `data=`).

Protocol (verified 3 videos, hosts pervl6/7/9; all requests SAME session/
connection — token is IP-bound, rotating egress IP => 403 `forbidden-vt`):
1. GET `https://pervl{N}.xtremestream.xyz/player/index.php?data={vid}`
   (Referer feettube.net) -> parse `XSFTK.boot("{vid}", "{token}")`,
   token `{24hex}.{expiry}`.
2. Header `X-XS-P: 1` + player Referer on API calls:
   - `GET /player/proto_api.php?data={vid}&op=key&vt={token}`
     -> 200, 16-byte AES-128 key (stable per video).
   - `GET /player/proto_api.php?data={vid}&op=manifest&vt={token}`
     -> 200 encrypted JSON; decrypt XOR with
     SHA256("M|{vid}|{token}") repeating 32-byte keystream.
     JSON: {quality: {td, n, durs[]}, cdn: [54 hosts pervl{N}.xspcdn{NN}.click]}.
     Qualities 480/720/1080 (some videos 480/720 only).
3. Segments (encrypted AES-128-CBC, IV = segment index as 16-byte
   big-endian integer), two equivalent routes:
   a. Signed: `op=sign&vt={tok}&q={quality}&i={index}` -> text nonce;
      `op=seg&vt={tok}&q={quality}&i={index}&n={urlencode(nonce)}`
      -> 200 octet-stream encrypted segment.
   b. Direct CDN (no sign/token, verified byte-identical):
      `https://{cdn[i % len(cdn)]}/cdn/down/{vid}/{quality}_enc/{quality}{index}.html`
      -> 200 text/html disguise, Range 206 works.
4. Decrypt each segment AES-128-CBC/PKCS7 with key from step 2 -> MPEG-TS
   (ffprobe verified: h264 1280x720 + aac, seg0 2.9029s = manifest dur).
   Concatenate TS segments in order = full video; or serve local HLS
   playlist pointing at a decrypting proxy/fLoader equivalent.
   Audio-only variant exists in engine: `&a=` instead of `&q=`.
Sample: vid c850c535... 2434.6s, 480/720 = 309 segs, 1080 = 321 segs.
For NOIR/Dart: implement steps 1-2 with one HttpClient (connection reuse),
build playlist with segment URLs on own proxy that AES-CBC-decrypts, or
download+decrypt+concat for downloads. Search-card duration blocker remains.
