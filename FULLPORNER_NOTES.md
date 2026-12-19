# FullPorner stream — hunt notes (2026-12-19)

Status: stored + mechanism verified only, NOT applied to the app.

## Mechanism (found 2026-12-19, real requests from this VM)

1. Search: `GET https://fullporner.com/search?q={q}` -> cards link to
   `/watch/{24-hex}`. Thumbnails: `imgs.xiaoshenke.net/thumb/{numericId}.jpg`
   (numeric id = stream id for numeric videos).
2. Watch page HTML contains the player iframe:
   `//fullporner.com/player/{rawId}/{qualityBitmask}`
   Examples verified on 3 videos:
   - watch 5ecc5c0b301fb25bc095b481 -> player acb3d663223bacbd11/13
   - watch 66ac2232b0f5ea62aa113f29 -> player 6144162/14
   - watch 6947e14dacc44923d9681464 -> player 2272303/14
3. Player page JS: `id = rawId.split('').reverse().join('')`
   (6144162 -> 2614416, matches thumb id; acb3d663223bacbd11 ->
   11dbcab322366d3bca). Quality bitmask: 1=360, 2=480, 4=720, 8=1080
   (13 = 360+720+1080, 14 = 480+720+1080).
4. Stream source built client-side, no XHR/hash needed:
   `https://xiaoshenke.net/vid/{id}/{quality}`
   Poster: `https://xiaoshenke.net/vid/{id}/720/i`.
   On video error the player retries with `/b` appended (backup).
5. `GET xiaoshenke.net/vid/{id}/{quality}` -> 302 to tokenized CDN URL:
   `//v{N}.xiaoshenke.net/s{0,1}/c1/{id}/{quality}/{token}/{expiry}`
   Token is issued server-side at redirect time (different every request,
   per quality), expiry ~1 hour after issuance. Changing the quality
   segment of a tokenized URL is not the way; request each quality from
   `/vid/{id}/{quality}` to get its own token.

## Verification / blocker

- Redirect issuance works from this VM for all qualities 360-1080
  (302 with fresh token each time), with Referer root/player/watch.
- BUT the tokenized CDN URL returns 403 from this VM even when the token
  was just issued to this VM, with: exact user headers, Sec-Fetch-*,
  Range 0-1 / 0-1023 / none, Referer root/player/watch, HTTP/2 curl
  following redirects, cookie jar (no cookies are set anywhere).
  `/b` backup suffix -> 404 here.
- User's own captured token (issued to his phone IP) also 403 here,
  404 without Referer.
- Conclusion: CDN (nginx on v{N}.xiaoshenke.net) rejects this VM's
  egress (datacenter/proxy IP, possibly IP-family mismatch between
  token issuance via Cloudflare and CDN check). This is an environment
  block, not a missing hash/token step: the user's Reqable capture
  proves the same URL shape plays on his phone with
  `Referer: https://fullporner.com/` and no cookies.

## Dart-ready steps (when user approves applying)

1. Fetch watch page, regex `/player/([^/"]+)/(\d+)`.
2. id = reverse(rawId); qualities from bitmask.
3. Stream URL per quality = `https://xiaoshenke.net/vid/{id}/{quality}`
   with headers Referer https://fullporner.com/ + mobile UA; let the
   player follow the 302 (or resolve Location manually, prefix https:).
4. Re-resolve at play time (token expiry ~1h); on error retry once
   with fresh resolve, then `/b` backup variant.
5. Must be verified on the user's phone — VM playback verification is
   impossible due to CDN IP rejection.
