# NOIR — Source Verification Matrix

## What the registry proves

- **45/45** configured `SourceDef` hosts have an exact corresponding entry in
  `kSourceProfiles`.
- **13/45** host assignments route to dedicated site-specific handlers in
  `_resolveSite` (12 handler labels; `kvsFlashvars` is shared by two configured
  hosts).
- **32/45** use a strict shared extraction family. They do not have 32 unique
  site-specific extractors; they share KVS, media-definition, setter, JSON-LD,
  JW/file, or raw-HLS field parsers.
- **41/45** have a page-N URL template in `lib/sources.dart`.
- **4/45** are intentionally page-1-only (reasons below).

This matrix describes implementation/configuration, **not a claim of current live
success**. The repair run did not make live requests to every site, did not play
45 videos, and did not validate page 2 and page 3 on physical iOS devices.

## Per-source mapping

| Source host | Playback profile | Extraction path | Pagination configuration |
|---|---|---|---|
| `enwww.ifuqyou.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `watchporn.to` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `www.porngo.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `www.porntrex.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `www.redtube.com` | `mediaDefinitions` | Strict shared field-family parser | Page-N template configured |
| `www.tnaflix.com` | `fileSrc` | Strict shared field-family parser | Page-N template configured |
| `www.whoreshub.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `www.xnxx.com` | `setVideoUrl` | Strict shared field-family parser | Page-N template configured |
| `www.youporn.com` | `mediaDefinitions` | Strict shared field-family parser | Page-N template configured |
| `x-fetish.tube` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `findhername.net` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `gotanynudes.com` | `contentUrl` | Strict shared field-family parser | Page-N template configured |
| `hornyfans.to` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `hornyfap.tv` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `leak.xxx` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `pimpbunny.com` | `rawHls` | Strict shared field-family parser | Page 1 only |
| `porn4fans.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `porndd.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `porntn.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `shareanynudes.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `sheeshfans.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `thotflix.com` | `fileSrc` | Strict shared field-family parser | Page-N template configured |
| `thothd.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `thotslife.com` | `contentUrl` | Strict shared field-family parser | Page-N template configured |
| `tsthots.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `ultrathots.com` | `kvs` | Strict shared field-family parser | Page 1 only |
| `viralxxxporn.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `www.3movs.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `www.tube8.com` | `mediaDefinitions` | Strict shared field-family parser | Page-N template configured |
| `x-tg.tube` | `kvs` | Strict shared field-family parser | Page 1 only |
| `xxbrits.com` | `rawHls` | Strict shared field-family parser | Page-N template configured |
| `xxthots.com` | `kvs` | Strict shared field-family parser | Page-N template configured |
| `www.eporner.com` | `epornerXhr` | Dedicated site handler | Page-N template configured |
| `fullporner.com` | `fullpornerPlayer` | Dedicated site handler | Page-N template configured |
| `www.youjizz.com` | `dataEncodings` | Dedicated site handler | Page-N template configured |
| `thotchicks.com` | `thotplayAes` | Dedicated site handler | Page-N template configured |
| `hornyleak.tv` | `hdplayerChain` | Dedicated site handler | Page 1 only |
| `influencersgonewild.com` | `fluidMp4` | Dedicated site handler | Page-N template configured |
| `leakporner.com` | `kauVidara` | Dedicated site handler | Page-N template configured |
| `leakslove.com` | `lplaygoPacked` | Dedicated site handler | Page-N template configured |
| `pornone.com` | `pornoneVid2` | Dedicated site handler | Page-N template configured |
| `www.fpo.xxx` | `kvsFlashvars` | Dedicated site handler | Page-N template configured |
| `www.thepornbang.com` | `kvsFlashvars` | Dedicated site handler | Page-N template configured |
| `allpornstream.com` | `apsMirrors` | Dedicated site handler | Page-N template configured |
| `feettube.net` | `xtremestream` | Dedicated site handler | Page-N template configured |

## Page-1-only sources

| Source | Recorded reason |
|---|---|
| `pimpbunny.com` | No reliable page-N route recorded; VM request returned HTTP 403, so pagination could not be verified. |
| `ultrathots.com` | No reliable page-N route recorded; VM request returned HTTP 403, so pagination could not be verified. |
| `x-tg.tube` | The recorded page-2 route returned byte-identical page-1 content (server pagination defect). |
| `hornyleak.tv` | No pagination holder found; recorded AJAX and /2/ routes returned 404. |

## Required evidence before calling a source “fully verified”

For each host, keep a sanitized and versioned fixture for: (1) search page 1,
(2) search page 2, (3) search page 3 or a confirmed end-of-results response,
(4) thumbnail and duration extraction, (5) a video page, (6) stream extraction,
(7) a successful playback probe, and (8) expired-token retry. Each fixture should
be tied to its source host and extractor version. Do not store session cookies,
user identifiers, signed tokens, or private URL query values in fixtures.

The runtime now fails closed for unregistered profiles and missing declared
fields. A parser returning no candidates is a visible source failure, not proof
that the site itself has no video.
