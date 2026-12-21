# Sites like feettube — specialized / full-scene, verified 2026-12-20

Excluded: NOIR 40 sources, waiting (thepornbang, fpo.xxx, feettube),
dropped (pornhub, xvideos, x-video, xx-videos, thothub).
Method: real requests from VM, browser UA. Homepage + search
(loveherfeet/femdom) + one video page where reachable.
"long20+" = duration strings >=20min found on the page.

## Ranked candidates

### 1. bdsmstreak.com — BDSM/femdom specialized ★ closest to feettube spirit
- Home 200, 50 imgs, 46 durations, 35 long20+.
- Search `/search?q=femdom` 200, 52 imgs, 50 durations, 22 long20+, max 126min.
- Video page `/video/82695/...` 200, 19 mp4 refs, no iframe → direct mp4 likely.
- Categories femdom/bondage/CBT etc. Review claims ~49k clips, 12,192 femdom.
- Next: full NOIR check (gibberish, pagination, stream probe).

### 2. hqporner.com — full studio scenes, HD/4K
- Home 200, printed catalog count 67,984 videos, `/studio/...` pages
  (e.g. /studio/free-brazzers-videos), pornstar pages.
- Search form `/?q=` but search request 403 from VM IP (homepage fine) —
  same IP-block pattern as thepornbang/fpo; needs user-connection verify.
- Durations not present in homepage HTML (JS-rendered cards).

### 3. pornone.com — full scenes, channels + pornstars
- Home 200, 227 imgs, 54 durations, 33 long20+.
- Search `/search?q=loveherfeet` 200, 154 imgs, 12 long20+, max 67min,
  titles literally "...full video loveherfeet".
- Video page 200, 14 mp4 refs, no iframe.

### 4. superporn.com — full scenes
- Home 200, 96 imgs, 49 durations, 37 long20+.
- Search `/search?q=loveherfeet` 200, 60 imgs, 26 long20+.
- Own embed player `/embed/{id}`.

### 5. allpornstream.com — full-scene aggregator
- Home 200, 125 imgs, 72 durations, 33 long20+.
- Search `/posts?search=loveherfeet` 200, 77 imgs, 53 long20+, max 66min.
- Video link pattern not yet isolated (JS cards).

### 6. fetishshrine.com — fetish/BDSM tube
- Home 200 "Free Fetish Porn, BDSM Tube", 121 imgs, 249 duration
  strings, 122 long20+.
- Search form action `/search/`; `?s=` ignored (returned homepage),
  `/search/femdom/` 404 → param still to find.

### 7. sxyprn.com — community full scenes
- Home 200, 152 imgs, 39 durations, 34 long20+, counts printed
  (54,478 / 101,781). Pornstar pages.
- Search test returned cards but 0 keyword hits → relevance doubtful.

### 8. trendyporn.com — channels/models
- Home 200, 40 durations-ish, 28 long20+; `/channels/`, `/models/`.
- Search `/search/loveherfeet/` weak: 9 imgs, 1 duration.

## Rejected / blocked in this pass
- yespornvip.com: loads, long durations, BUT video pages embed
  xvideos.com/embedframe → dropped-source embed, reject.
- daftsex.com → redirects to redtube (already in NOIR).
- freshporno.net → redirects to youporn (already in NOIR).
- xhamster.com: loads, search durations mostly short/JS; weak fit.
- spankbang.com, xgroovy.com, porndish.com, femdom-pov.me,
  heavyfetish.com, kink.com, footworship.com: 403 from VM.
- footfetishtube.com, feetporn.tv, footporn.net, fullxxxmovies.com:
  connection closed.
- fetishfemdom.com, femdomtube.com, beeg.com: load but no usable
  cards/durations in HTML (JS shells).
- xxxfiles, hellporno: load, durations present but 0 long20+ on home
  (clip tubes, not full-scene).
- spicevids, txxx, xfreehd (beta): load, no durations in HTML.
- pornhat, pussyspace, xmegadrive: load, some long, generic tubes,
  lower priority than ranked list.
