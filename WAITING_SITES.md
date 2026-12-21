
## thepornbang.com — WAITING (2026-12-20)
Checked: search/thumbnail/duration/pagination PASS; gibberish returns random (relevance gate handles); playback get_stream failed from VM IP ("error 1") BUT user verified 2026-12-20 from his PC with vdl.py: probe HTTP 206 video/mp4, 196MB, download started. So playback works from residential IP. User decision 2026-12-20: keep on waiting list, do not add yet.

## fpo.xxx — WAITING (2026-12-20)
Search /search/{query}/ PASS 24 relevant cards; thumbnail (data-original) + duration PASS 24/24 >30s; gibberish returns 0 videos PASS; pagination ?from_videos=2 PASS 0 overlap. Playback: flashvars video_url/video_alt_url get_file/32/{hash}.mp4, token IP-bound, 403 from VM — same as thepornbang. Reject _preview.mp4 links. Needs user-connection verification. Notes: FPO_NOTES.md.

## feettube.net — WAITING (2026-12-20)
Specialized feet site: studio hierarchy, /stars/ models, scene descriptions, 64 cards/page, LoveHerFeet studio 465 full scenes. Search ?s={query} PASS; gibberish 0 cards PASS; pagination PASS. Blockers: search cards have NO duration (studio/category cards do); playback via pervl6.xtremestream.xyz obfuscated JS engine + blob, no mp4/m3u8 in page, VAST preroll must be rejected. Notes: FEETTUBE_NOTES.md.

## FEATURE — cross-site dedupe (WAITING, do not apply yet, 2026-12-20)
User spec: many sites carry the same video. Add filtering: if same title AND exactly same duration, OR title matches 100%, keep only one copy — prefer the best site that supports fast download without restrictions; if both/all are restricted, keep one at random. Do NOT apply now; waiting list only.

## allpornstream.com — WAITING (2026-12-20)
Search /posts?search={q} PASS (feet 1227, milf 13922 results, 24 cards relevant); thumbnail+duration PASS 24/24 full scenes; gibberish 0 PASS; pagination &page=2 PASS. Playback via Mixdrop/Doodstream embeds; Mixdrop signed mp4 extracted but 403 IP-bound from VM; Doodstream Cloudflare-blocked here. Reject preview mp4. Needs user-connection verification. Notes: ALLPORNSTREAM_NOTES.md.

## pornone.com — ACCEPTED, ready to add (2026-12-20)
Search /search?q={q} desktop UA 35 cards relevant; thumbs th-eu4.pornone.com; duration gate drops <30s; pagination /search/{page}?q= 0 overlap; gibberish returns random (relevance gate zeroes). Playback VERIFIED from VM: direct signed mp4 s{NNN}.pornone.com/vid2/{token}/{expiry}/{bucket}/{id}/{id}_{W}x{H}_{k}k.mp4, 1080p+406p, Range 206 even without Referer. Reject ad/LIVE card + gallery.vcmdiawe.com clips; accept only vid2 links matching video id. Notes: PORNONE_NOTES.md. Awaiting user go-ahead to add.

## FEATURE — tap status bar scroll-to-top (WAITING, 2026-12-20)
iOS behavior: tapping top/status bar scrolls to top. Add to ALL app pages. Waiting list only.

## fpo.xxx — playback VERIFIED by user 2026-12-20
User ran vdl.py on video 1364202 from his connection: 720p probe HTTP 206 video/mp4 total=1,266,325,975 bytes, download started. Note extraction must skip junk candidates (page URL itself, duplicate get_file variants) and probe until valid. Now accepted, awaiting user go-ahead to add.

## allpornstream.com — ACCEPTED 2026-12-20 (user-verified)
Extraction fixed in vdl.py: Next.js RSC double-escaped embed_url + hosting_provider; Mixdrop domain mixdrp.click -> mxcontent.net signed mp4; Streamtape #botlink JS assembly (static divs are traps). User test: mixdrop probe 206 video/mp4 total=507,535,220 bytes, download started. Doodstream-only posts remain Cloudflare-blocked; app should prefer mixdrop/streamtape mirrors and skip dood-only. Awaiting user go-ahead to add.

## feettube duration recheck 2026-12-20
Studio/listing pages: 64 cards with span.time_dur durations. Search ?s= template: 0 time_dur (confirmed desktop+iPhone UA). Video page: no duration. Workaround: category/studio listing search where possible; manifest total duration known at extraction for gate verification.
