# allpornstream.com — NOIR check (2026-12-20)

Verdict: WAITING. All conditions pass except playback verification, blocked by IP-bound signed URLs from this VM (same as thepornbang/fpo). Extraction method fully identified.

## Evidence (real requests)
- Search: `https://allpornstream.com/posts?search={query}` 200.
  - feet: total 1227, 24 cards/page, 24/24 titles relevant.
  - milf: total 13922, 24 cards, 24/24 relevant.
  - Site is Next.js; cards in JSON-LD ItemList: name, thumbnailUrl, duration (ISO PT), @id = `/post/{uuid}/{slug}`.
- Thumbnail + duration: 24/24 both. Durations long/full scenes (feet min 1803s among parsed, milf min 732s), all >=30s.
- Gibberish `zzxqwvkj`: 200, 0 cards, 0 results. PASS.
- Pagination: `&page=2` 200, 24 cards, 0 overlap with page 1. Note explicit `&page=1` ordering differed (12/24 overlap with default) — ranking may shuffle; cache page 1 as usual.
- Playback: no direct stream on post page (`"direct":[]`). Embeds per post (often 2 mirrors): mixdrop (`mxdrop.to/e/{code}`) and doodstream (`doply.net/e/{code}`, `doodstream.com/e/{code}`, `vide0.net/e/{code}`), in JSON `embed_url`/`hosting_provider`.
  - Mixdrop: embed page 200 (redirect mxdrop.st), packed JS unpacks to `MDCore.wurl="//{server}.mxcontent.net/v2/{code}.mp4?s=...&e=...&_t=..."`. Probe from VM: 403 text/html with all Referer variants — signed URL IP-bound, VM egress rotates.
  - Doodstream: embed redirects to playmogo.com, Cloudflare 403 "Just a moment" from VM.
  - So playback unverified here, not a site failure; needs user-connection/phone confirmation like thepornbang (which then worked).
- Traps: preview mp4 on img.apstream.org (`preview_video_*.mp4`) must be rejected; in-stream ad placements in page JSON; download mirror links (filehost) ignore.

## For NOIR implementation
Parse JSON-LD for cards (title/thumb/duration/post URL). Extract embed_url list, prefer mixdrop: fetch embed, unpack P.A.C.K.E.R., take MDCore.wurl, play with Referer = embed URL, same connection/IP as extraction. Doodstream fallback needs pass_md5 flow + Cloudflare may block.

## Update 2026-12-20 late — vdl extraction fixed
RSC flight payload double-escaped: \\"embed_url\\":\\"https://mixdrp.click/e/{code}\\" + hosting_provider (mixdrop/streamtape/doodstream), mirror list duplicated. Mixdrop domain is mixdrp.click -> mxdrop.st. Streamtape real link assembled by JS into #botlink (substring), static divs are decoy tokens; host may vary (streamtapeadblockuser.art). Both signed URLs IP-bound: probe 403 from VM, extraction verified. Doodstream-only posts: Cloudflare 403, clear message. yt-dlp generic grabs 156KiB preview — vdl now validates >1MB+magic and deletes preview.
