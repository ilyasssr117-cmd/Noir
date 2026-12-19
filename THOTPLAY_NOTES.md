# ThotPlay / ThotChicks playback — hunt notes (2026-12-19)

Status: stored + verified only, NOT applied to NOIR (user instruction:
store, verify, do not apply until everything is checked).
Source site confirmed by user: thotchicks.com. ThotChicks was removed from
NOIR for failing playback verification; this is its per-site method.

## Full extraction chain (verified 2026-12-19, 3 videos)

1. **Video page** (WordPress slug URL, e.g. `https://thotchicks.com/{slug}/`)
   contains iframe + JSON-LD `embedUrl`:
   `https://thotplay.com/e/{videoId}` (10-char id, e.g. `9Ia5Z1YyNq`,
   `MexCPU5fgs`, `DiuUXwW82R`). Regex: `thotplay\.com/e/([A-Za-z0-9]+)`.
2. **Embed page** `GET https://thotplay.com/e/{videoId}` with
   `Referer: {thotchicks page}` (no referer also works; a foreign referer
   like thothub.to returns a page WITHOUT the player config — referer is
   checked here). Inline JS contains:
   - `const videoURL = '<base64>';` — CryptoJS AES passphrase-encrypted
     (OpenSSL `Salted__` format) master playlist URL.
   - `decryptLink(videoURL, '<32 hex>')` — the passphrase, in clear in the
     same page. **Rotates on every embed fetch** (verified: two fetches
     seconds apart gave different keys), so always parse it fresh; never
     hardcode.
   - `portadaURL` poster, encrypted with the same key.
   - config JSON: thumbnails VTT `https://cdn.thotplay.com/{id}/thumbnails.vtt`,
     stats endpoint (ignore).
3. **Decrypt**: CryptoJS `AES.decrypt(enc, passphrase)` = EVP_BytesToKey
   (MD5, no iteration) deriving AES-256 key+IV from passphrase + 8-byte
   salt in the base64 payload, AES-256-CBC, PKCS7. Verified with
   `openssl enc -aes-256-cbc -d -base64 -A -pass pass:{key} -md md5`.
   Result: `https://thotplay.com/api-embed/{videoId}/index.m3u8?token={JWT}`.
   No separate token-issuing API call — the JWT is minted server-side when
   the embed page is rendered and delivered inside the encrypted URL.
4. **JWT**: payload `{videoId, ip, ts, iat, exp}`, **exp = iat + 120s** for
   embed-issued tokens (user's captured variant token had +600s). IP claim
   is the embed fetcher's IP but was NOT enforced on playlist fetch from a
   different IP. Treat as 2-minute expiry: extract right before playback,
   re-fetch embed to refresh (new key + new token each time).
5. **Master playlist** `index.m3u8?token=...` lists variants
   `index_{2160p,1440p,1080p,720p,480p}.m3u8?token=...` (subset per video;
   vertical videos label by long side, e.g. 720x1280 = index_1080p).
   Each variant URL carries its own token.
6. **Variant playlist** lists `.ts` segments on `cdn.thotplay.com` with
   `verify=` tokens (53 segments for a 2m37s video, ~3s each).

## Referer rules (verified)

- Embed page: thotchicks page referer or none = config present;
  foreign referer (thothub.to) = config withheld.
- Master/variant playlist: none, thotchicks.com, or thotplay embed referer
  = 200; thothub.to referer = 404
  `{"error":true,"message":"You do not have access to this","tokenValido":false}`.
- Segments: none or `https://thotplay.com/e/{videoId}` = 206 video/mp2t;
  thotchicks.com or thothub.to referer = 403.
- **For the app: send `Referer: https://thotplay.com/e/{videoId}` on ALL
  HLS requests (master, variant, segments)** — the only referer verified
  at every step. Do NOT send the thotchicks page as referer to segments.

## Dart-ready steps (later, not applied)

1. GET thotchicks page (cookie jar, iPhone UA), regex videoId from iframe.
2. GET embed with page referer; regex `videoURL` base64 + passphrase.
3. EVP_BytesToKey-MD5 + AES-256-CBC decrypt (needs an AES implementation:
   add a crypto package or port AES; `crypto` package alone has no AES).
4. Play master m3u8 (adaptive) or pick variant by height; headers:
   Referer embed URL + UA. Quality switching = variant URLs from master,
   same video.
5. On 403/404/expired: re-run steps 2–3 for a fresh token (2-min TTL);
   never cache the m3u8 URL beyond ~1 minute.

## Limitations

- Token TTL 120s from embed render — extraction must happen at play time,
  and long pauses/seeks after expiry may need re-extract + resume position.
- Passphrase and token rotate per fetch; any hardcoding breaks.
- Quality labels can exceed actual width on vertical video; trust
  RESOLUTION in master, not the `index_NNNNp` name.
- Verified from VM (search page, 3 video pages, embeds, master, variant,
  segment Range probe). On-device HLS playback not yet verified.
