# x-fetish / x-tg / x-x-x (VXTUBE method) + smart search — 2026-12-21

## What VXTUBE does (jee-main)
- Sources: fetish=x-fetish.tube, trans=x-tg.tube, straight=x-x-x.tube
  (lib/content_source.dart). Search template `/search/{query}/{page}/`
  for all three (lib/video_repository.dart, scraper.dart searchUri).
- Extraction: flashvars `video_url`/`video_alt_url` (+ `_text` labels),
  ranked candidates, preview rejection (scraper.dart _extractStreams).
- Playback headers: iPhone UA + Referer=video page + Origin=site origin
  (media_headers.dart streamHeaders).
- Cookies: visit site ROOT first, then the video page, collect scoped
  cookies, send them on the stream request; resolve redirect chain
  with Range probe, strip Cookie/Referer cross-origin
  (video_repository.dart getPlaybackCookieHeader, playback_source.dart,
  stream_resolver.dart).

## Live verification (real requests, 2026-12-21)
- Without root visit: get_file 403 on x-fetish and x-tg (cookies from
  search+page alone insufficient).
- Root (sets kt_acctoken) -> search -> video page (sets kt_qparams)
  -> get_file with session cookies + Referer + Origin:
  - x-fetish: 206 video/mp4, total 427,260,350
  - x-tg: 206 video/mp4, total 421,911,074
  - x-x-x: 206 video/mp4, total 318,790,124 (1 of 3 sampled; other
    two CDN probes timed out from VM)
- Search/pagination (query feet): x-fetish 34/34/34, x-tg 40/40/40,
  x-x-x 36/36/36 cards p1/p2/p3, 0 overlap each step.
- Gibberish `zzxqwvkj`: 0 video links on all three.

## NOIR changes
- x-tg search template `?q=` -> `/search/{slug}/` + verified
  pageTemplate (was page-1-only; old route returned identical p1).
- x-x-x.tube added as 46th source, kvs profile, verified pagination.
- streams._resolve: root warmup GET before page fetch for the three
  tube hosts. net.headers: Origin from referer origin (all playback/
  download/probe paths already send sessionCookies).
- Smart search (user rule): trust site search results; title mismatch
  alone never drops a card. Excluded only: no-result pages and pages
  where nothing is title-relevant (gibberish/random fallback).
  Thumbnail + >=30s gates unchanged. Applied in HTML/APS/JSON parsers
  and cache seed; score still orders exact matches first.

## Caveats
- No Flutter/Dart SDK on this machine: analyze/test NOT run here,
  zero-issues not claimed; run on CI.
- iOS playback device-pending (probe 206 != AVPlayer proof).
- x-x-x CDN probe timeouts from VM on 2/3 samples; extraction and
  one full 206 verified.
