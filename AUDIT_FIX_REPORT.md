# NOIR audit fix report (2026-12-21)

Fixed: MAJOR-01 scoped cookies (Domain/Path/Secure/Expiry, host-only
default, referer-session merge only via explicit sessionCookies opt-in
for player/download/probe); MAJOR-02 profile-driven dispatch
(profileForHost for all 45, dedicated failure no longer degrades to
generic mining, shared profiles prefer their verified field);
MAJOR-04 whole-word relevance, no dropped short/stop words (token-edge
match only for >=4-char brand concatenations, art != party);
MAJOR-05 isDisplayableResult (>=30s+thumb+url) in parser seed, disk
cache, Store restore, StableResults; MAJOR-06 download cancel cleanup
gates restart per key; MAJOR-07 SeekAccumulator pending target;
MAJOR-08 per-source pagination metadata (onHasNext), aggregate >=20
inference removed; MAJOR-10 header 20s + body idle 30s timeouts,
.part kept resumable; MAJOR-11 HLS-only shows Stream only, no dead
Download/Retry; MAJOR-12 generation invalidation for resolve + probe
flights; MAJOR-13 getBytes 16MB cap + max 2 concurrent AES segments;
MINOR-02 unicode titleKey; MINOR-03 no BackdropFilter when opaque;
MINOR-04 PageBar 44pt, category strip 48; MAJOR-UX-01 Dynamic Type
cap removed; MINOR-05 stale results cleared immediately on query
change; MINOR-06 Diag structured diagnostics (stage/category/status,
no URLs/cookies/tokens, never UI).

Kept by user rule (conflict with audit, intentional):
- MAJOR-03/TEST-01: playable-copy swap in same position was
  user-ordered 2026-12-20 (doodstream-only copy must not shadow a
  direct copy; position never changes). Kept.
- MINOR-01: 100% title-match dedupe regardless of duration was
  user-ordered 2026-12-20. Kept.

Not code-fixable here:
- MAJOR-09: pimpbunny/ultrathots pagination unverifiable (403 from
  VM), x-tg repeats page 1, hornyleak has no route: all four stay
  page-1-only per source, no guessed templates.
- TEST-03: live per-site page1/2/3 + playback fixtures need device/
  residential network; profile coverage test added instead.

Verification: no Flutter/Dart SDK on this machine, so analyze/test
could NOT be run here. Run flutter analyze (goal zero incl. infos)
and flutter test on CI/device before claiming. Device-pending:
cookie session opt-in playback, dedicated-no-generic behavior,
Dynamic Type large sizes, HLS Stream-only label.
