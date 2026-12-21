# NOIR GPT-version merge report (2026-12-21)

Base: GPT "Full Repaired Project" (built on our audit-fix). Latest site fixes
(fix7) applied onto it by 3-way merge (audit-fix = base). Original
~/workspace/noir-flutter untouched; work done in a copy.

## What GPT changed (vs audit-fix) — KEPT
- Fail-closed extraction: strict profile parsers, no generic mining fallback
  in production (extractForProfile), KVS quoted/unquoted property names.
- Page-overlap protection: onlyNewPageItems per source/query.
- Seek reset on scrub/flash timeout (player.dart, watch.dart).
- Download status chip: Checking / Stream only / Unavailable non-interactive,
  no dead Download/Retry buttons.
- Category chip touch target 44pt (home.dart height 52/padding 4).
- Honest sources.dart header (configured != live-verified).
- AUDIT_REPAIRS.md + SOURCE_VERIFICATION_MATRIX.md documentation.

## GPT changes REJECTED (regressions vs user rules / measured behavior)
1. Immutable displayed results + title+duration dedupe — violates user rule
   2026-12-20 (100% title dedupe; playable copy swaps in same position,
   restricted mirror must not shadow direct copy). Restored our StableResults.
2. Strict complete-token relevance, no foot/feet synonym — would drop
   loveherfeet results for query "feet". Restored token-edge >=4 matching
   (feet in loveherfeet, art != party) + feet/foot synonym.
3. Cookie cross-site allowlist only watchporn.to->zload.cc — would break
   measured session-cookie playback (ifuqyou, porntn). Restored scoped jar +
   sessionCookies opt-in for player/download/probe only; search/thumbnails
   remain scoped. GPT's domain-root cookie validation kept.

## Latest site fixes applied on GPT base (fix7)
- pornone/thepornbang svg-first search parser (live spot-check 2026-12-21:
  pornone search 200, 184,649 bytes, 22 hd.svg icons present — parser skips
  svg imgs; fix7 measured 0->33 / 0->16 passing cards).
- porntn doorway extractor, thotslife image-candidate rejection, xxbrits
  rawHls->kvs, leakporner host-dispatch (luluvids), feettube host regex
  (pervl|j|xporn) + XSFTK 3rd-arg + segment-probe route fallthrough.
- Gif-placeholder probe: image/* + GIF/PNG/JPEG/WebP magic rejection,
  Range bytes=0-511, TS sync at 0/188/376.
- test/fix7_test.dart added; audit_test merged.

## Caveats (honest)
- No Flutter/Dart SDK on this machine: flutter analyze/test NOT run,
  zero-issues not claimed. Run on CI.
- iOS playback device-pending for all sources; probe 206 != AVPlayer proof.
- 38/45 working by live probe evidence 2026-12-21, 7 cannot-verify-from-VM
  (pimpbunny, x-tg, fullporner, hornyleak, fpo, whoreshub, x-fetish).
