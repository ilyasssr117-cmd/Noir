# NOIR — Audit Repair Notes

## Applied changes

1. **Cookie isolation** — Cookie storage now applies host-only/domain, path,
   secure-scheme, expiry and prefix checks. Domain attributes are constrained to
   known source-domain roots. Cross-host referer-cookie forwarding is denied by
   default and permitted only for the documented `watchporn.to` → `zload.cc`
   pair. This is a conservative allowlist, not a complete Public Suffix List
   implementation.
2. **Fail-closed stream extraction** — The 45 configured hosts map to declared
   profiles. Thirteen host assignments use dedicated handlers; the other 32 use
   strict shared field-family parsers. If the declared field is absent, runtime
   resolution returns no candidate rather than falling back to arbitrary URL,
   base64, or percent-decoding mining. The generic `Streams.extract` helper is
   retained for isolated parser tests only. The KVS parser accepts quoted and
   unquoted declared property names.
3. **Immutable displayed results** — A later source can no longer replace the
   URL or thumbnail of a card that has already been displayed. Late duplicates
   are dropped. Within a not-yet-displayed batch, exact normalized-title plus
   exact-duration duplicates retain the best source copy. Same-title videos with
   different durations are kept separate.
4. **Strict query matching** — Every query token, including short words, must
   match a complete token in the title or decoded URL. Partial-token matching and
   the implicit `foot`/`feet` synonym are removed. Unicode letters and digits
   are supported.
5. **Page overlap protection** — Later-page results are compared against all
   earlier results from the same source and query. A page that repeats earlier
   results is treated as having no new results; cumulative identities are kept
   per source/query/page session.
6. **Cache integrity** — The shared displayability rule is enforced on fresh
   parse results and restored cache/store seeds: valid URL, thumbnail, and
   duration of at least 30 seconds.
7. **Download lifecycle** — Per-video cleanup serialization prevents an older
   cancellation cleanup from deleting a newly restarted partial file. Header and
   body-inactivity timeouts turn stalled transfers into resumable failures.
8. **Fresh stream retry** — Stream invalidation advances a generation so new
   callers do not join an older in-flight resolve and stale results cannot refill
   the cache.
9. **Player seek feedback** — Rapid seek taps advance from the pending requested
   position, direction changes rebase from the real controller position, and
   scrubbing resets the pending seek chain and overlay feedback.
10. **Download actions** — Download is not shown as an enabled action when no
    progressive candidate exists. Embed/HLS-only and unavailable states are
    presented as non-interactive statuses.
11. **HLS memory bounds** — Segment reads have explicit size/concurrency limits
    in the existing FeetTube path to reduce large in-memory spikes.
12. **Accessibility and glass fallback** — Dynamic Type is not globally capped;
    pager hit targets are at least 44 points; the navigation header skips blur
    when the opaque glass fallback is active.
13. **Diagnostics** — Internal diagnostics record stage, error category and HTTP
    status without persisting URLs, cookies, authorization headers or tokens.

## Important limitations — not claimed as completed

- The 45-host profile mapping is complete, but **45 independently verified
  extraction methods are not established**: 13 host assignments use dedicated
  site handlers and 32 share strict field-family parsers. Creating fake unique
  wrappers would not make those sources independently verified.
- The 41 configured page-N templates have historical source-code notes, but
  this repair run did not live-test every host's page 2 and page 3. Four hosts
  remain page-1-only for the recorded reasons in
  `SOURCE_VERIFICATION_MATRIX.md`.
- Website markup, access controls, CDN tokens and playback availability can
  change. Fixtures and live checks are required to establish current success.
- No Dart or Flutter executable is installed in the editing environment.
  `flutter analyze`, `flutter test`, Android build, iOS build, and physical-device
  playback/download validation could not be run here.
- Cookie Domain validation is intentionally conservative and based on known
  source-domain roots; it is not a general-purpose browser cookie implementation.

## Validation commands to run on a machine with Flutter 3.35+ and Dart 3.9+

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build apk --release
# On macOS with Xcode and signing configured:
flutter build ios --release --no-codesign
```

Do not label the build release-ready until these commands pass and the source
fixture matrix has been exercised against live sites and real iOS playback.
