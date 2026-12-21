# fpo.xxx — NOIR acceptance check (2026-12-20)

Example: https://www.fpo.xxx/video/1364202/summer-kline-keeping-his-secret-affair-with-sister-s-boyfriend-30-11-26/
KVS-style site. App untouched.

## Results (real requests from VM, iPhone UA, cookies)
1. **Search PASS** — template from search form: `https://www.fpo.xxx/search/{query}/`
   - feet: 200, 24 cards, 24/24 titles contain feet/foot
   - milf: 200, 24 cards, 24/24 titles contain milf
   - (first feet/milf attempts timed out 000; retry 200 in ~1.4s — flaky, not blocked)
2. **Thumbnail + duration PASS** — 24/24 cards each query; thumbs lazy-load:
   `data-original="https://www.fpo.xxx/contents/videos_screenshots/{bucket}/{id}/320x180/{n}.jpg"`
   (src is a 1px placeholder — parser must read data-original). Thumb fetch verified 200 image/jpeg.
   Durations 24/24, min 65s (feet) / 216s (milf), all ≥30s.
3. **Gibberish PASS** — `/search/zzxqwvkj/` 200, 10,298 bytes, **0 video cards** (no random fill).
4. **Pagination PASS** — `/search/{q}/?from_videos={page}`; page 2 = 24 cards, 0 overlap with page 1.
   (`/search/feet/2/` = 404.)
5. **Playback: extraction PASS, VM probe BLOCKED (IP-bound)** — video page flashvars:
   - `video_url` = LQ mp4, `video_alt_url` = HQ 720p mp4 (`video_alt_url_hd: '1'`)
   - pattern: `https://www.fpo.xxx/get_file/32/{hash}/{bucket}/{id}/{id}[_720p].mp4/?v-acctoken=...`
   - 302 → `https://videos14.fpo.xxx/remote_control.php?file=...&acctoken=...`
   - acctoken decodes to `hash|expiry|size|fpo.xxx|0|{client IP}|hash` — **bound to the
     requesting IP**. VM egress rotates, so CDN probe returned 403 text/html for both
     qualities despite Referer+cookies. Same failure class as thepornbang, which worked
     from the user's residential IP (206 video/mp4). On a phone (single IP) extraction
     should play; user can verify with his downloader on the example link.
6. **Traps** — 13 `_preview.mp4` get_file links on the video page (related-video hover
   previews) must stay rejected; only flashvars video_url/video_alt_url are streams.
   Logo gif + lazy placeholder imgs must not be taken as thumbs.

## Verdict: WAITING (like thepornbang)
Search/thumbs/duration/gibberish/pagination all pass. Playback extraction pattern is
standard KVS flashvars but cannot be probe-verified from this VM due to IP-bound tokens.
Accept once user confirms playback from his connection/phone.
