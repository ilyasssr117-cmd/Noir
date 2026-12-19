# Remaining 5 removed sites — player-method investigation (2026-12-19)

Status: stored + verified only, NOT applied to the app (user instruction:
«متطبقوش تنقلب كلشي»). All five tested with real requests, iPhone Safari
UA, referer/cookie jar, no evasion. **Verdict: 5/5 SOLVED** (extraction +
Range probe), each with its own mechanism below. Search-template corrections
found for influencersgonewild and leakporner.

---

## youjizz
# youjizz.com playback extraction — SOLVED (2026-12-19)

## Verdict
SOLVED, trivially: signed stream URLs are embedded directly in the video page HTML
(and identically in the embed page). No XHR, no hash derivation, no AES, no player
iframe chase needed. The "player iframe" method also works but is redundant.

## Mechanism
GET the video page (or embed page) with a normal UA; parse one inline JS array:

    var dataEncodings = [ {"quality":"720","filename":"//cdne-mobile.youjizz.com/videos/...-1280-720-....mp4?validfrom=...&validto=...&rate=...&hash=...",
                           "is_old_origin":"0","version":"2","name":"720p"}, ... ];

- JSON array, `\/` escaped slashes (standard jsonDecode handles it).
- Each quality appears twice: MP4 entry then HLS entry, plus a final "Auto" HLS entry.
  - MP4: `//cdne-mobile.youjizz.com/videos/<a/b/c/d/e>/<hash>-<W>-<H>-<kbps>-h264.mp4?...`
  - HLS per-quality: `//abre-videos.youjizz.com/_hls/videos/.../<same>.mp4/master.m3u8?...&hdl=-1&...`
  - HLS Auto (ABR urlset): `//abre-videos.youjizz.com/_hls/videos/.../<hash>-,426-240-334,640-360-526,...,-h264.mp4.urlset/master.m3u8?...&hdl=-1&...`
- Site's own JS discriminates MP4 vs HLS by `filename.indexOf('_hls') === -1` (MP4)
  vs `!== -1` (HLS); replicate that, don't rely on extension alone (HLS path contains `.mp4/`).
- Protocol-relative URLs: prepend `https:`.
- Player in page is `<video id="yj-fluid">` / `yj-fluid-mobile` (Fluid Player), fed from
  this array after age-verification check in JS — but the array is server-rendered
  regardless; no age gate blocks the HTML fetch.
- Embed page `https://www.youjizz.com/videos/embed/{id}` (id = trailing digits of video
  URL slug; also in og/embedUrl meta) returns 200 with the SAME `dataEncodings` array
  (smaller page ~38-41 KB vs ~130-135 KB). Either source works; embed is the cleaner fetch
  if the app already knows the numeric id. Note: embed fetch was tested with session
  cookies + referer; video-page fetch was tested fresh/no-cookie and worked.

## Signed URL / expiry rules
Query: `validfrom`, `validto`, `rate`, `hash` (URL-encoded base64-ish), HLS adds `hdl=-1`.
- Observed: validfrom = fetch_time - 86400, validto = fetch_time + 86400
  (e.g. fetch 2026-12-19T19:08Z epoch 1797707301; validfrom 1797620887, validto 1797793687).
  => URLs live ~24 h after extraction. Do not cache stream URLs beyond that; re-extract.
- `rate` scales with quality (64128 @240p ... 2249280 @2160p; Auto = 36864). Keep query intact.
- Referer: NOT required. Cookies: NOT required. Verified by re-requesting MP4, HLS master
  and .ts segment from a fresh session with no referer and no cookies -> all 206/200.
- IP binding: not testable from one egress IP; assume possible (hash may cover IP as on
  sister CDNs) — extract on-device, don't share URLs across devices. Unverified either way.
- No blocks/429/CAPTCHA encountered with iPhone Safari UA + referer + cookie jar;
  homepage, /search/feet-1.html, 3 video pages, 2 embed pages all 200.

## Evidence (end-to-end, 2 videos + 1 parse-only)
1. https://www.youjizz.com/videos/jane-wilde-cute-little-feet-4k-74725182.html — 200, 13 encodings
   (240/360/480/720/1080/2160 MP4 + same HLS + Auto).
   - MP4 720p Range bytes=0-1023 -> 206 video/mp4, Content-Range bytes 0-1023/479710870,
     ftypisom...moov at head (faststart). Same result no-referer/no-cookie.
   - HLS Auto master -> 200 application/vnd.apple.mpegurl, 2657 B, variants
     426x240 BANDWIDTH=333135 ... 1280x720 1377469, 1920x1080 3673321, (+2160, I-frame playlists).
     Variant index-f1-v1-a1.m3u8 -> 200, VOD, TARGETDURATION 6, seg-*.ts with same signed query.
     Segment Range -> 206 video/MP2T, bytes 0-1023/57528, TS sync byte 0x47, no referer/cookie.
   - Embed /videos/embed/74725182 -> 200, same 13 encodings.
2. https://www.youjizz.com/videos/cum-on-feet-compilation-62822921.html — 200, 9 encodings
   (240-720 MP4+HLS+Auto). MP4 720p Range -> 206 video/mp4, /269355480, ftyp+moov.
   HLS Auto -> 200, 1750 B, 240-720 variants; variant playlist 200 VOD; segment 206
   video/MP2T /90616 no referer/cookie. Embed 62822921 -> 200, same 9 encodings.
3. https://www.youjizz.com/videos/shy-love-gets-her-feet-jizzed-on-158898.html (2009 upload)
   — 200, 5 encodings (240/360 MP4+HLS+Auto). Parse-verified only; a follow-up stream probe
   of its stored URLs hung >90 s with no output and was killed (inconclusive, possibly slow
   CDN edge / throttling after many probes — not counted as evidence either way).

Quality variants depend on source: up to 2160p on 4K uploads, 720p typical, 360p on old ones.
HLS codecs avc1.64001f + mp4a.40.2 (AAC), FRAME-RATE 29.97/30.

## Dart implementation steps
1. GET video page URL (or https://www.youjizz.com/videos/embed/{id} if id known) with
   iPhone Safari UA, Referer https://www.youjizz.com/ (harmless, not required), cookie jar optional.
2. Regex: `var dataEncodings = (\[.*?\]);` with dotAll; jsonDecode group 1.
   (Non-greedy to first `];` worked on all 3 pages; array contains no nested `];`.)
3. For each entry: url = 'https:' + filename; isHls = filename.contains('_hls');
   quality = name ('720p' / 'Auto'), numeric quality field as string.
4. Prefer HLS "Auto" entry for adaptive playback (single master.m3u8, ABR + I-frames),
   or MP4 entries if the player/download path wants progressive files (faststart moov,
   Range/seek supported, 206 verified). Offer per-quality HLS entries for fixed quality.
5. Pass URL to player as-is; no extra headers needed (referer/cookie not required —
   sending Referer https://www.youjizz.com/ is safe if the app does it globally).
6. Treat URLs as ~24 h-lived: extract at play time, never persist; on 403/expired,
   re-fetch page and re-parse. Keep full query string (hash/rate/validto/hdl) untouched.
7. Fallback if dataEncodings absent: fetch embed page by numeric id and repeat;
   if still absent, fail that video (possible removed/geo/age-gated variant — not observed).

## Caveats
- Verified from one IP/egress, 2026-12-19; IP-binding of hash untested.
- Old-video (158898) stream probe inconclusive (hang, killed) — extraction parse was fine.
- No app code modified.

---

## hornyleak
# hornyleak.tv playback extraction — SOLVED (verified 2026-12-19)

## Verdict
SOLVED via nested player-iframe chain. No AES/XHR-hash/token computation client-side.
Plain HLS master URL is in the hdplayer.gives embed page HTML (JWPlayer config).
Reproduced end-to-end on 4 videos (33971, 33070, 33153, + older 9500 for quality check),
segment Range-probed on 3. No app code modified.

## Chain (2 hops, video page can be skipped)
1. Search: GET https://hornyleak.tv/search/?q=feet -> 200 (redirects to www), KVS site
   (PHPSESSID, kt_qparams cookies). Video links: /video/{id}/{slug}/
   e.g. /video/33971/molly-little-takes-a-bbc-load-to-her-feet/
2. Video page itself has NO stream/flashvars; player is iframe:
   <iframe src="https://www.hornyleak.tv/embed/{id}/">
   => extractor can skip video page: GET https://www.hornyleak.tv/embed/{id}/ directly
      (id parsed from search-result URL). ~3 KB page, sole content is nested iframe:
   <iframe src="https://hdplayer.gives/embed/{code}">
      33971 -> 9U7OpWxuW24Z7Vh ; 33070 -> m4LF72Ic8XAtFPO
      33153 -> xJ6lKXe4iw3hj95  ; 9500  -> xygdrv8OR2kPAA7   (15-char code, stable per video)
3. GET https://hdplayer.gives/embed/{code}  (~41 KB, JWPlayer 8.25.6, BEpeak HLS system)
   Regex: sources:\s*\[\{\s*file:"([^"]+)",type:"hls"\}\]
   => file:"https://hdplayer.gives/list/enc1<base64...>==",type:"hls"
   Token = "enc1" + double-base64 of binary (server-side encrypted; do NOT decode —
   use URL as-is). Also in page: image poster hdplayer.gives/upload/photos/...,
   thumbs track /upload/videos/.../thumbs.vtt, qualityLabels 480/720/1080/2K/4K (labels only).
4. GET that /list/enc1... URL = HLS MASTER playlist
   200, Content-Type application/x-mpegURL, Access-Control-Allow-Origin: *,
   Cache-Control no-store. Variants (33971/33070/33153): 1920x1080 (4.10 Mbps),
   1280x720 (2.91 Mbps), 842x480 (0.96 Mbps), avc1+mp4a.40.2.
   Older 9500: only 1280x720 + 842x480. Variant URLs: https://hdplayer.gives/m3u/<base64>
5. Variant playlist: 200 application/x-mpegURL, segments are MPEG-TS disguised as .txt
   on rotating hosts swa3/swa4/swa5/swa7/swa8/swa9/swa10...swa12.top:
   https://swa3.top/upload/videos/2026/11/<hash>_video/480p_0.txt  (~8.34s each)
   33971:384 segs, 33070:201, 33153:134 (480p).

## Evidence (segment Range probe, bytes=0-1023)
- 33971 seg0: 206, Content-Type text/plain, Content-Range bytes 0-1023/1417332, first byte 0x47 (TS sync)
- 33070 seg0: 206, text/plain, bytes 0-1023/418300, 0x47
- 33153 seg0: 206, text/plain, bytes 0-1023/135172, 0x47

## Referer / cookie / IP / expiry rules (all tested)
- NONE required at any step: hornyleak /embed/, hdplayer /embed/, /list/ master,
  /m3u/ variant and swa*.top segment all returned 200/206 with iPhone Safari UA only,
  no Referer, no cookies (fresh session each). Also works with Referer set (browser-like).
  Sending Referer https://www.hornyleak.tv/ + UA is still recommended for politeness/future-proofing.
- Token stability: refetching 33971 minutes later gave IDENTICAL hdplayer code and
  IDENTICAL /list/enc1... token => deterministic per-video, no per-session/nonce expiry
  observed. IP-binding not testable from one IP; no evidence of it (no cookie/session tie).
  Still: extract fresh at play time, don't cache long-term.
- One hdplayer fetch timed out at 20s once (slow origin), retries ~1.3s. Use >=30s timeout + 1 retry.
- No 403/429/Cloudflare challenge encountered (both hosts behind Cloudflare, DYNAMIC).

## Caveat for Flutter player
Segments are .txt / text/plain TS. ExoPlayer (Android) sniffs TS and plays such HLS fine;
AVPlayer (iOS) is usually OK with HLS segment content-type but this MUST be phone-verified
before claiming playback (same class of risk as other BEpeak/hdplayer sites). If AVPlayer
rejects, fallback options: local HLS proxy rewriting segment URLs/content-type, or WebView player.
Master URL itself has no .m3u8 extension either (/list/enc1...) — pass explicit HLS format
hint if the player plugin supports it (e.g. VideoFormat.hls / formatHint).

## Dart implementation steps (for NOIR, not applied)
1. Parse numeric id from result URL: RegExp(r'/video/(\d+)/').
2. GET https://www.hornyleak.tv/embed/{id}/  headers: iPhone Safari UA, Referer = video page URL.
   Regex: <iframe src="(https://hdplayer\.gives/embed/[^"]+)"
   (Generalise host: capture any https://[^"]+/embed/[^"]+ iframe in case hdplayer domain rotates —
    BEpeak hosts rotate domains; keep hdplayer.gives as known, accept any non-hornyleak iframe.)
3. GET that URL, Referer https://www.hornyleak.tv/embed/{id}/, timeout 30s, retry once.
   Regex: file:"(https://[^"]+/list/enc1[^"]+)",type:"hls"  (fallback: file:"([^"]+)",type:"hls")
4. Return that URL as HLS stream; headers for player: UA only (Referer https://hdplayer.gives/ optional).
   Quality selection = native HLS ABR (1080/720/480); no manual variant picking needed.
5. On failure (no iframe / no list match): mark site extraction-failed, do not guess patterns.

## Scripts / raw captures
/tmp/hl_extract.py (end-to-end extractor used for 33070/33153/33971), /tmp/hl_hd33971.html,
/tmp/hl_embed33971.html, /tmp/hl_v0.html (video page), /tmp/hl_search.html

---

## influencersgonewild
# influencersgonewild.com — playback extraction: SOLVED

Date: 2026-12-19. Method: real HTTP (python requests, iPhone Safari UA, cookie jar — no cookies ever set/needed). No app code modified.

## Verdict
SOLVED, trivially — there is NO player iframe, embed host, token, AES, or HLS. It is a WordPress site with an inline FluidPlayer (`cdn.fluidplayer.com/3.55.0/fluidplayer.min.js`) over a plain `<video><source type="video/mp4">` in the post HTML. The only two traps, which presumably killed the old NOIR verification:
1. **Dead stored CDN hosts** — the `<source src>` host is often `cdn01/cdn06/cdn07.influencersgonewild.net`, which are unreachable. The page's own inline JS rewrites the host to a random one of `["cdn04","cdn05"]` before FluidPlayer starts. Extractor must do the same rewrite.
2. **Referer hotlink protection** — the mp4 returns 403 without a correct Referer.
Plus search template was wrong (below).

## Search
- NOIR template `https://influencersgonewild.com/search/?q=test` → **404**.
- Real WP search `https://influencersgonewild.com/?s=video` → 200, 108448 bytes, 12 post links. Homepage also 200 (140848 bytes). Post URLs are root-level slugs: `https://influencersgonewild.com/<slug>/`.

## Page structure (3 posts inspected in full, 6 more end-to-end)
Only iframe on the page is Google Tag Manager. Video markup, verbatim pattern:
```html
<script src="https://cdn.fluidplayer.com/3.55.0/fluidplayer.min.js"></script>
<video id="<file_stem>" width="300" height="150">
  <source src="https://cdnXX.influencersgonewild.net/videos/<file_stem>.mp4" type="video/mp4" />
</video>
<script>var cdn_hosts=["cdn04","cdn05"];const cdn_random=Math.floor(Math.random()*cdn_hosts.length);
var video_id="...",video_src=jQuery("#"+video_id+" source").attr("src"),url_obj=new URL(video_src);
if(hostname=url_obj.hostname.replace(/^[^.]+\./g,""),hostname.match(/influencersgonewild.net/g)){
var src_replace="https://"+cdn_hosts[cdn_random]+".influencersgonewild.net"+url_obj.pathname;
jQuery("#"+video_id+" source").attr("src",src_replace),...}</script>
<script>var myFP = fluidPlayer('<file_stem>', {layoutControls:{...}, vastOptions:{adList:[...]}})</script>
```
No quality variants: exactly one `<source>` per post, no HLS/m3u8 anywhere, no signed query string, no expiry. Photo-only posts exist (e.g. `/killer-katrin-nude-strip-onlyfans-set-leaked/` → 200, 0 `<video>` tags) — extractor must return null for those; they will appear in search results.

## Evidence — end-to-end reproduction (search → post → parse → host rewrite → Range probe)
All probes: `Range: bytes=0-1023`, Referer = post URL, iPhone UA, fresh session/no cookies.
| Post slug | Stored source host | Raw probe | Rewritten cdn05 (or cdn04) probe |
|---|---|---|---|
| elfgirltalia-lilahanne-...-adc269efeb | cdn05 | — (already live) | 206 video/mp4, bytes 0-1023/27798070, `ftypisom` |
| genesis-lopez-...-1c2c1b005c | cdn06 | connection error (host unreachable) | 206 video/mp4, /22780478, ftypisom (cdn04 and cdn05 both) |
| emily-cheree-nude-pov-boob-tease-... | cdn05 | — | 206 video/mp4, /2750532, ftypisom |
| emily-rinaudo-...-80bdeccde0 | cdn05 | — | 206 video/mp4, /27019605, ftypisom |
| ashley-tervort-...-b | cdn04 | 206 /9658286 | 206 /9658286 (identical size) |
| chloe-wildd-...-db1a1a7ceb | cdn07 | connection error | 206 video/mp4, /23169141, ftypisom |
| kat-wonders-weekly-139-f | cdn01 | connection error | 206 on cdn04, /158004670, ftypisom |

7/7 videos playable after rewrite; cdn04 and cdn05 serve identical bytes/sizes for the same path (interchangeable mirrors). Stored hosts cdn01/cdn06/cdn07 consistently fail to connect (proxy reports remote end closed without response) — consistent with the site's own JS deliberately rewriting away from them; treat only cdn04/cdn05 as live. Caveat: dead-host evidence is from this VM's egress proxy, but the site's own rewrite script corroborates it.

## Referer / cookie / UA / expiry rules (probed on emily-cheree mp4, cdn05)
- Referer = exact post URL → 206. Referer = `https://influencersgonewild.com/` → 206. Referer = another post → 206. Referer = `http://influencersgonewild.com/` → 206. **Any path on non-www influencersgonewild.com works.**
- No Referer → **403** text/html (nginx). Referer `https://example.com/` → 403. Referer `https://www.influencersgonewild.com/` → **403** (www does NOT count!). Referer = cdn host itself → 403.
- UA irrelevant (python-requests UA + correct Referer → 206). Cookies: none set by site, none needed (fresh requests session). No token/IP binding/expiry in URL — static path `/videos/<stem>.mp4`; Range supported (206 + Content-Range; no Accept-Ranges header but ranges work).

## Dart implementation steps
1. Fix search template to `https://influencersgonewild.com/?s={q}` (URL-encode q); parse root-level post links, excluding /category/ /tag/ /page/ /hot/ /trending/ /a-z/ /submit/ etc.
2. GET post page with iPhone Safari UA + `Referer: https://influencersgonewild.com/`.
3. Regex `<video[^>]*>\s*<source\s+src="([^"]+)"[^>]*type="video/mp4"` (fallback: any `https://cdn\d+\.influencersgonewild\.net/videos/[^"]+\.mp4`). If none → photo post, return null.
4. **Rewrite host**: replace `^https://[^/]+\.influencersgonewild\.net` with `https://cdn05.influencersgonewild.net` (keep pathname). Optionally parse `cdn_hosts=[...]` from the page and pick from it, falling back to cdn04 on connection failure — do NOT use the stored host as-is.
5. Play/download with headers `Referer: <post URL>` (or `https://influencersgonewild.com/` — must be non-www) + normal UA. No cookies needed. Single mp4 quality; video_player/ExoPlayer/AVPlayer can stream it directly with those headers; downloads need the same Referer header.
6. If cdn05 fails, retry same path on cdn04 (and vice versa) before giving up.

---

## leakporner
# leakporner.com — playback extraction investigation
Date: 2026-12-19 (UTC). Method: python requests/curl, iPhone Safari UA
(Mozilla/5.0 iPhone OS 17_0 ... Version/17.0 Mobile/15E148 Safari/604.1),
Referer + cookie jar. No app code modified. No blocks/429 encountered
(intermittent proxy timeouts only, succeeded on retry).

## VERDICT: SOLVED — via player3 (vidara.to) JSON API -> HLS
Reproduced end-to-end on 3 videos, master+variant+segment probed.
Player1 (luluvids) also unpacks to HLS but its CDN 403'd in this
environment (see below); player3 is the clean primary path.

## Site structure
- https://leakporner.com/ serves 200 but canonical/assets/video links are
  https://tv.leakporner.com/... (WordPress + RetroTube theme).
- NOIR search template /search/?q={q} is WRONG: GET /search/?q=test
  302-> https://tv.leakporner.com/magxnumb-gets-fucked-during-apartment-search/
  (WP slug redirect). Real search form: GET https://tv.leakporner.com/?s={q}
  (also leakporner.com/?s=test works). Title: "test" - LeakPorner.
- Video page: https://tv.leakporner.com/{slug}/ (~61.7 KB). No direct
  iframe/m3u8/mp4 in HTML. Player is JS-injected:
    <div id="kauvideo" data-post-id="252762">
    buttons: class="change-video" data-player="player1".."player6"
    <script id="kau-v-script">const kauCfg={"api":"https:\/\/tv.leakporner.com\/wp-json\/kau\/v1\/stream","nonce":"515c3eeefa"}; ...
  JS: fetch(kauCfg.api,{method:'POST',headers:{'Content-Type':'application/json',
      'X-WP-Nonce':kauCfg.nonce},body:JSON.stringify({id:postId,p:playerKey})})
      -> {u: embedUrl} -> iframe.src = u

## Step 1: kau API (embed URL per player)
POST https://tv.leakporner.com/wp-json/kau/v1/stream
Headers: Content-Type: application/json, X-WP-Nonce: {nonce scraped from page},
         Referer: {video page}, Origin: https://tv.leakporner.com
Body: {"id":"252762","p":"player3"}   (id as string or int both 200)
-> 200 application/json {"u":"https://vidara.to/e/oyDdvLgO7qDF"}  (~0.25 s)

Controls: no nonce -> 401 rest_forbidden; wrong nonce -> 403
rest_cookie_invalid_nonce; no Referer -> 200; bad player -> 404 {"err":1};
no cookies needed. Nonce was identical (515c3eeefa) on every page during
the session (WP nonce tick) — still scrape it fresh per video page, never hardcode.

All 6 players, video post 252762:
  player1 https://luluvids.top/e/uqh1egajpxxi
  player2 https://bysezoxexe.com/e/w9j1xwrwuk9h     (SPA shell, /assets/index-*.js)
  player3 https://vidara.to/e/oyDdvLgO7qDF          <-- SOLVED path
  player4 https://my3cloud.com/e/a38fnedgfn57       (embed GET 403 text/plain)
  player5 https://streamtape.com/e/Rg9Y1vLAK1FdMRD  (see fallback notes)
  player6 https://player.abyssplayer.com/Mlb3Vv3bmb (encrypted `datas` + service worker)
Other videos: 252751 -> player1 luluvids.top/e/0sqiha2br7xs, player3 vidara.to/e/7kmwPMcCiBKd
              252737 -> player1 luluvids.top/e/o9jvrmoeyflg, player3 vidara.to/e/zCQrFRVo83ck
All 3 sampled videos had all 6 player buttons.

## Step 2 (primary): vidara API -> HLS
filecode = last path segment of embed URL (oyDdvLgO7qDF).
POST https://vidara.to/api/stream
Headers: Content-Type: application/json, Referer: {embed url}, Origin: https://vidara.to
Body: {"filecode":"oyDdvLgO7qDF","device":"ios","codecs":[]}
-> 200 JSON keys: default_sub_lang, filecode, streaming_url, subtitles,
   thumbnail, title (empty), vast_ads, vast_provider, view_token
   streaming_url = https://s7-s501690.s1q2105.com/hls/{32-char id}/master.m3u8?token={121-char opaque}
Controls: works with NO embed-page visit, NO cookies, NO Referer/Origin;
device "web" and omitting device/codecs also 200. (Embed page itself is
200/44.8 KB and its JS does exactly this POST; fetching it is unnecessary.)
Token expiry: opaque, not decoded — treat as short-lived, extract at play
time, re-extract on 403. view_token embeds a unix timestamp.

## Step 3: HLS probe (all 3 videos)
Master: GET streaming_url, fresh session, no cookies, no Referer ->
200 application/vnd.apple.mpegurl. Single variant (source quality only):
  252762: 1920x1080 avc1.640028/mp4a.40.2 BANDWIDTH=2600000 -> index_1920x1080.m3u8
  252751: 1280x720  avc1.640020/mp4a.40.2 BANDWIDTH=1560000 -> index_1280x720.m3u8
  252737: 1280x720  avc1.640020/mp4a.40.2 BANDWIDTH=3000000 -> index_1280x720.m3u8
Variant: relative URL, no token -> 200 mpegurl, VOD, 250-293 segments,
  4-10 s each. Segment names disguised: seg_1920x1080_000.woff2 / .woff / .js
Segment Range bytes=0-1023, no Referer and with vidara Referer both:
  252762: 206 font/woff2        Content-Range bytes 0-1023/6671744
  252751: 206 application/font-woff  bytes 0-1023/553660
  252737: 200 application/javascript (Range ignored, full 830772 B)
  First byte 0x47 ('G@') = MPEG-TS sync. So: real TS segments, fake
  extension/content-type. AVPlayer/video_player usually accept via playlist
  sniffing, but this MUST be verified on device; if iOS rejects segment
  content-type, use a local HLS proxy rewriting segment URLs/content-type,
  or fall back to player1/player5.

## Fallback players
player1 luluvids.top/e/{code}: 200/77.7 KB, JWPlayer setup inside Dean
Edwards packed eval(function(p,a,c,k,e,d)...). Unpacking (standard
base-N word substitution) yields:
  jwplayer("vplayer").setup({sources:[{file:"https://{rand}.tnmr.org/hls2/02/04962/{code}_h/master.m3u8?t={token}&s={unix}&e=28800&f={fileid}&i=0.3&sp=0"}],...duration:"2585.87",qualityLabels:{"5143":"HD"}})
  Reproduced unpack on all 3 videos (fresh t/s each fetch, e=28800 = 8 h).
  BUT master GET -> 403 nginx in this environment with embed/root/lulustream
  Referer, Origin, Sec-Fetch, curl and requests alike. This VM's egress IP
  rotates between connections (observed 104.29.200.165 / .193.195 / .197.140),
  and XFS-style tokens are commonly IP-bound (i param) — likely explanation,
  UNPROVEN. On a phone (single IP, extract+play same device) it may work;
  needs on-device test before relying on it. Not needed if vidara plays.
player5 streamtape: embed contains ideoolink innerHTML assignments
  "PREFIX" + '' + ('JUNK...get_video?id=..&expires=..&ip=..&token=..').substring(a).substring(b)
  Randomised split each fetch; in this environment the reconstructed host
  was often decoy-corrupted (streamtapb.com, strbeamtape.com, get_vibeo)
  and a clean get_video returned 200 text/html 48 B instead of redirect.
  ip= param = IP-bound, expires ~+19 h. Unreliable here; last resort.
player2 byse: 2.9 KB SPA shell only (not investigated further).
player4 my3cloud: embed 403. player6 abyss: encrypted datas + SW (hard).

## Dart implementation steps (NOIR)
1. GET video page (tv.leakporner.com/{slug}/) with iPhone Safari UA,
   Referer https://tv.leakporner.com/. Cookie jar not required.
2. Regex: id="kauvideo" data-post-id="(\d+)" ;
   kauCfg=\{"api":"([^"]+)","nonce":"([^"]+)"\} (unescape \/).
   Also collect data-player="player(\d+)" to know available players.
3. POST kau api, json {"id":postId,"p":"player3"},
   headers Content-Type application/json, X-WP-Nonce, Referer video page,
   Origin https://tv.leakporner.com. Parse {"u": embedUrl}.
   If player3 missing/404, iterate other players in order 3,1,5,2,6,4.
4. filecode = Uri.parse(embedUrl).pathSegments.last (vidara only).
   POST https://vidara.to/api/stream json {"filecode":code,"device":"ios","codecs":[]},
   Referer embedUrl, Origin https://vidara.to. Parse streaming_url.
   (Skip fetching the embed page.)
5. Play streaming_url as HLS with headers {User-Agent: iPhone Safari,
   Referer: embedUrl} (Referer not required, proven harmless).
   Single quality variant; no quality picker possible from this source.
6. On play failure/403: re-run steps 1-4 fresh (nonce + token rotation),
   then try player1 unpack path, then player5.
7. Search fix: use https://tv.leakporner.com/?s={Uri.encodeQueryComponent(q)}
   instead of /search/?q=.
8. Verify on iOS device: disguised segment extensions/content-types
   (.woff2/.js, font/*) under AVPlayer; if rejected, local playlist proxy.

---

## leakslove
# leakslove.com — playback extraction investigation (2026-12-19 ~19:07–19:12 UTC)

## Verdict: SOLVED (via PLAYER 02 / lplaygo → luplaylu / Lulustream packed JWPlayer config)
No app code modified. All requests: python `requests`, iPhone Safari UA
(`Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1`),
cookie jar per session, normal referers. No evasion; the one Cloudflare challenge encountered (playmogo) was left alone.

## 1. Site structure
- Homepage `GET https://leakslove.com/` → 200, WordPress (kingtube theme), ~92.7 KB.
- Search template confirmed: `GET https://leakslove.com/?s=test` → 200, video-post links.
- Video page: NO direct stream, NO `<video>`/`<source>`, no m3u8/mp4 in page HTML.
  Player is a tab list `#sourcetabs` of `<a class="myLink" href="EMBED" target="iframeembedplayer">PLAYER 0N</a>`
  plus `<iframe id="myiframe" name="iframeembedplayer" src="about:blank">`; inline jQuery sets
  `myiframe.src = href` on click; `cover()` defaults to PLAYER 01.
- Five embed hosts, same order on every page sampled (3 homepage posts, 1 search post, 1 post from `/page/100/`):
  1. `https://vidara.to/e/{code}` (PLAYER 01, default)
  2. `https://lplaygo.com/e/{code}` (PLAYER 02) ← solved path
  3. `https://playmogo.com/e/{code}` (PLAYER 03) → 403 Cloudflare "Just a moment..." — not pursued
  4. `https://voe.sx/e/{code}` (PLAYER 04) → JS redirect page to another host — not needed
  5. `https://bysesukior.com/e/{code}` (PLAYER 05) → SPA shell ("Byse Frontend") — not needed
- PLAYER 01 (vidara) embed page contained a script attempting a JS redirect to a different
  mirror host; that redirect was not followed and vidara was not needed once PLAYER 02 solved.

Sampled video pages → PLAYER 02 codes:
| page slug (truncated) | lplaygo code | duration (from config) |
|---|---|---|
| strawberryshortcakeee-… | `vvsow98pm44x` | 249.92 s |
| june-juniper-… | `pkpw9n27ub5j` | 970.84 s |
| aria-fincher-… | `dz3bom3q8fgv` | 1378.80 s |

## 2. Embed mechanism (PLAYER 02)
- `GET https://lplaygo.com/e/{code}` (Referer: leakslove video page) → **301 → `https://luplaylu.com/e/{code}`** → 200, ~76.9 KB.
  Only cookie set: `lang=1`. Title/branding: Lulustream. Also works with **no referer at all** (fresh session, verified).
- Page contains a classic Dean Edwards packed script:
  `eval(function(p,a,c,k,e,d){while(c--)if(k[c])p=p.replace(new RegExp('\\b'+c.toString(a)+'\\b','g'),k[c]);return p}('…',36,22x,'…|…'.split('|')))`
  Observed `a=36`, `c=222–223`, packed `p` ≈ 1850 chars. Unpacked locally in Python (no eval of remote code).
- Unpacked config begins:
  `jwplayer("vplayer").setup({sources:[{file:"https://{random}.tnmr.org/hls2/02/04903/{code}_h/master.m3u8?t={43-char base64url}&s={unix}&e=28800&f={file_id}&i=0.3&sp=0"}],image:"https://img.lulustream.co/{code}_xt.jpg",duration:"…",'qualityLabels':{"3313":"HD"},…})`
- Do NOT construct the stream URL from the code alone: CDN subdomain is random per file
  (`uwTlTavTQoDN`, `CxI6PAFhBj2z`, `nm8bcfdtc4vx` for the 3 samples), `t` token rotates on
  every embed fetch, `f` is a numeric file_id (24517366 / 24517191 / 24516780).

## 3. Stream verification (end-to-end, ≥2 videos + master on a 3rd)
Master playlist (all 3): `200 application/vnd.apple.mpegurl`, single variant only:
- v0: `BANDWIDTH=3314081,RESOLUTION=1080x1920,FRAME-RATE=25.000,CODECS="avc1.4d4028,mp4a.40.2"` (vertical)
- v1: `BANDWIDTH=3053384,RESOLUTION=1920x1080,…` ; v2: `BANDWIDTH=3282621,RESOLUTION=1920x1080`
- i.e. one HD rendition ~3.0–3.3 Mbps, no adaptive ladder, no quality choice to expose.

Variant playlist `index-v1-a1.m3u8` (same query string): 200 mpegurl, VOD,
`#EXT-X-TARGETDURATION:10`, **`#EXT-X-KEY:METHOD=AES-128,URI="…/encryption.key?{same query}"`** (standard HLS AES-128, no IV attribute),
segments `seg-{n}-v1-a1.ts?{same query}`, 10 s each (v0: 25 segments, v1: 98 segments).
- Key: `GET encryption.key?…` → 200 `application/octet-stream`, 16 bytes.
- Segment Range probe (v0 and v1): `Range: bytes=0-1023` → **206 `video/MP2T`**,
  `Content-Range: bytes 0-1023/4061184` (v0) and `bytes 0-1023/4193536` (v1). Segment bytes are AES-encrypted (no 0x47 sync byte) as expected.

## 4. Referer / cookie / IP / expiry rules
- Referer: **not required anywhere** — embed, master, variant, key and segment all returned
  200/206 in a fresh session with no referer and no cookies (immediately after extraction).
  Embed-referer and leakslove-referer also work. Sending the embed URL as Referer is harmless; do it for safety.
- Cookies: none needed for stream (only `lang=1` on embed host, different domain from CDN anyway).
- Token params: `s` = unix issue time (matched fetch time), `e=28800` (presumed 8 h validity — not waited out),
  `t` = 43-char token rotating per embed fetch, `i=0.3`, `sp=0`, `f` = file_id.
- Verified still valid from a fresh session at t+121 s. BUT one earlier reuse of a master URL
  several minutes later (across separate tool calls) returned nginx **403** for master and variant.
  Consistent with IP-binding of the token (this VM's egress IP appears to rotate) and/or a shorter
  real TTL than `e` suggests; which one is unproven from here.
  → Rule for the app: extract on-device immediately before playback, never cache/share the
  master URL, and re-extract once on a 403. On-device extraction+playback share one IP, so this should be a non-issue.

## 5. Dart implementation steps
1. `GET` video page (iPhone Safari UA, Referer `https://leakslove.com/`). Parse
   `#sourcetabs a.myLink` hrefs; select the one whose host contains `lplaygo` (fallback: 2nd tab).
   Do not use PLAYER 01 default.
2. `GET` that embed URL with Referer = video page; follow redirects (301 to `luplaylu.com` today —
   accept any redirect host, keep the `/e/{code}` path; host may rotate like other Lulustream mirrors).
3. In embed HTML find the script starting `eval(function(p,a,c,k,e,d)`. Parse the four args:
   `p` (single-quoted JS string, handle `\'`, `\\`, `\n`, `\uXXXX` escapes), `a` (36), `c`, `k` (single-quoted, split on `|`).
4. Unpack (Dean Edwards): for `i = c-1 … 0`, if `k[i]` non-empty, replace word-boundary
   occurrences of `i` in base-`a` (digits `0-9a-zA-Z`) in `p` with `k[i]`. Use a regex `\b{token}\b`
   (escape token) or a single-pass tokenizer; ~223 replacements on ~1.9 KB is trivial.
   (Reference Python unpacker used here: `/tmp/unpack_lulu.py`.)
5. Regex the unpacked text: `sources:\[\{file:"([^"]+)"\}` → master.m3u8 URL. Optionally also
   `duration:"([\d.]+)"` and `image:"([^"]+)"` (thumbnail `img.lulustream.co/{code}_xt.jpg`).
6. Hand master URL to the player with headers `{User-Agent: iPhone Safari UA, Referer: embed URL}`.
   Native HLS (AVPlayer/ExoPlayer) handles the AES-128 `EXT-X-KEY` automatically; ensure headers
   propagate to variant/key/segment requests (referer isn't strictly required, UA may matter).
   If NOIR ever downloads instead of streaming: fetch `encryption.key` (16 B), IV = media sequence
   number (no IV attr in playlist), AES-128-CBC decrypt each `.ts`.
7. On 403 from playlist/segment: re-run steps 2–5 once for a fresh token, then fail. Never persist the URL.
8. Fallbacks if lplaygo breaks: other tabs exist (vidara/voe/byse) but were not verified here;
   playmogo is Cloudflare-challenged from this IP — do not attempt to bypass.

## 6. Caveats
- Verified 2026-12-19 from this VM's IP only; phone playback (AVPlayer + header propagation) still needs on-device confirmation.
- `e=28800` expiry and IP-binding are inferred from params + one delayed 403, not proven.
- Embed host already redirects (lplaygo→luplaylu); match by tab position/host substring, not exact host.

---

