# pornone.com — NOIR check (2026-12-20)

Verdict: **ACCEPT** (ready to add when user says; app untouched).

## Search
- Template: `https://pornone.com/search?q={query}` (desktop UA; iPhone UA returns fewer cards: 12 vs 36)
- Pagination: `https://pornone.com/search/{page}?q={query}`
- feet p1: 35 real cards (+1 ad card), 35/35 relevant. milf p1: 33 cards, 32/33 relevant.
- feet p2: 33 cards, 0 overlap with p1.

## Cards
- Anchor: `a.videocard`, href `https://pornone.com/{category}/{slug}/{id}/`
- Duration: `.durlabel` text, present 35/35 (feet p1 all >=30s; feet p2 has 4 cards <30s, milf p1 1 card 00:20 — duration gate drops them)
- Thumbnail: `img.thumbimg`, real URL in `src` (first 2) or `data-src` (lazy rest):
  `https://th-eu4.pornone.com/t/{bucket}/{id}/[bd]{n}.jpg` — 35/35 real thumbs. Ignore svg icons (hd.svg/addto.svg).
- Ad trap: 1 sponsored card per search page (javascript:void(0) / LIVE cam cards) — not a videocard href, excluded by card pattern.

## Gibberish
- `zzxqwvkj` returns 35 random cards, 0 relevant, no no-result marker.
  Site FAIL, manageable: NOIR relevance gate (all query words) zeroes it.

## Playback (verified from VM)
- Video page HTML contains direct signed mp4s:
  `https://s{NNN}.pornone.com/vid2/{token}/{expiry}/{bucket}/{id}/{id}_{W}x{H}_{bitrate}k.mp4?lang=en`
- Qualities seen: 1920x1080_4000k and 720x406_500k (some videos only 720x406). No HLS.
- Probe (Referer video page): HEAD 200 video/mp4, Range 206, ftypisom.
  Example 28:49 video: 406p = 129,860,623 B; 1080p = 886,386,497 B. Accept-Ranges: bytes.
- Works without Referer too (Range probe 206). Token+expiry in path; extract fresh at play time.
- Note: python-requests session probes timed out on s3xx hosts; curl with same UA/Referer succeeded — use fresh connection per extraction.
- Ad trap: video page also contains 12 `gallery.vcmdiawe.com/.../*.20.mp4` ad clips — only accept `s*.pornone.com/vid2/` URLs matching the video id.
