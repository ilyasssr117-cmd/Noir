# NOIR fix7 — 7 broken sources (2026-12-21)

Live evidence per site; iOS playback device-pending for all.
No Flutter/Dart SDK on this machine: analyze/test NOT run here —
run on CI (goal zero issues incl. infos).

1. porntn — hosted pages (10/14 sampled) already KVS flashvars,
   probe 206 (480p 106MB / 1080p 392MB, session cookie mandatory).
   Doorway pages (4/14) link btn-play to porndd.com same slug;
   new dedicated `porntnDoorway` follows it, porndd flashvars
   probe 206 (82MB/150MB).
2. thotslife — contentUrl poster jpg at trusted rank filtered out
   real mp4 (HEAD 200, 110MB). extract() now rejects image
   candidates (.jpg/.png/.gif/.webp/.svg) at every rank.
3. xxbrits — profile rawHls→kvs: flashvars get_file 720p probe
   206 total 68,742,481; sponsored live-cam m3u8 no longer kept.
4. leakporner — player numbering rotates; dispatch on embed host.
   player1 luluvids on both sampled videos: packed JW config →
   HLS master probe 200 mpegurl. vidara CDN 404, my3cloud CF 403
   (not bypassed), streamtape IP-bound — skipped, not guessed.
   Byse PoW+AES-GCM route cracked but not implemented (fallback
   only if luluvids rotates away).
5. pornone — search scan-all-imgs: 0→33 passing cards live
   (35 cards, 2 legit duration drops).
6. thepornbang — same parser fix: 0→16 passing (8 relevance
   drops). Playback token still IP-bound from VM (error 1);
   user-verified 206 from his connection earlier.
7. feettube — host regex pervl/j/xporn anchored to player path
   (13/64 embeds were non-pervl); XSFTK.boot regex loosened
   (3rd arg); route A now segment-probes before accepting
   (j2/pervl7-9 playlists 404 on segments → fall to route B
   encrypted, verified decrypt→TS on j2/xporn/pervl6).

Gif placeholder: probe Range widened 0-511, image/* type and
GIF/PNG/JPEG/WebP magics rejected, TS requires sync at 0/188/376
('G'=0x47 false-accept closed).

Files: lib/search.dart, lib/net.dart, lib/streams.dart,
test/fix7_test.dart (new), test/audit_test.dart (profile rename),
FIX7_REPORT.md.
