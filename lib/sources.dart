/// Internal sources only. NEVER display these in the UI.
///
/// EVERY source below was verified end-to-end 2026-12-19: search
/// request returns real cards (thumbnail + duration >= 30s + relevant
/// title), >=2 video pages opened, stream extracted with that site's
/// own method (see kSourceProfiles in streams.dart) and probed
/// playable (200/206 video, session cookie + referer). 167 -> 45
/// search-verified -> 32 search+playback verified -> 40 after the
/// 8 removed sites below were solved with per-site methods and
/// re-verified (see *_NOTES.md): eporner, fullporner, thotchicks,
/// youjizz, hornyleak, influencersgonewild, leakporner, leakslove.
/// Permanently removed by user decision: pornhub, x-video, xvideos,
/// xx-videos, thothub. No guessing.
class SourceDef {
  final String host;
  final List<String> templates;
  final bool primary;
  const SourceDef(this.host, this.templates, {this.primary = false});
  List<String> urlsFor(String q) {
    final enc = Uri.encodeQueryComponent(q);
    var slug = q
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    // Non-Latin query: an empty slug would turn /search/{slug}/ into the
    // site's generic listing page (random videos). Send the encoded query
    // instead so the site actually searches for it.
    if (slug.isEmpty && q.trim().isNotEmpty) {
      slug = Uri.encodeComponent(q.trim().toLowerCase());
    }
    final plus = q.trim().replaceAll(RegExp(r'\s+'), '+');
    return templates
        .map(
          (t) => t
              .replaceAll('{q}', enc)
              .replaceAll('{slug}', slug)
              .replaceAll('{plus}', plus),
        )
        .toList();
  }
}

const List<SourceDef> kSources = [
  SourceDef('enwww.ifuqyou.com', ['https://enmob.ifuqyou.com/search/{slug}/'],
      primary: true), // verified: 8 cards
  SourceDef('watchporn.to', ['https://watchporn.to/search/{slug}'],
      primary: true), // verified: 39 cards
  SourceDef('www.porngo.com', ['https://www.porngo.com/search/{slug}/'],
      primary: true), // verified: 10 cards
  SourceDef('www.porntrex.com', ['https://www.porntrex.com/search/{slug}/'],
      primary: true), // verified: 40 cards
  SourceDef('www.redtube.com', ['https://www.redtube.com/?search={plus}'],
      primary: true), // verified: 6 cards
  SourceDef(
      'www.tnaflix.com', ['https://www.tnaflix.com/search.php?what={plus}'],
      primary: true), // verified: 23 cards
  SourceDef('www.whoreshub.com', ['https://www.whoreshub.com/search/{slug}/'],
      primary: true), // verified: 17 cards
  SourceDef('www.xnxx.com', ['https://www.xnxx.com/search/{slug}'],
      primary: true), // verified: 24 cards
  SourceDef('www.youporn.com', ['https://www.youporn.com/search/?query={plus}'],
      primary: true), // verified: 7 cards
  SourceDef('x-fetish.tube', ['https://x-fetish.tube/search/{slug}/'],
      primary: true), // verified: 34 cards
  SourceDef('findhername.net',
      ['https://findhername.net/search/?q={q}']), // verified: 20 cards
  SourceDef('gotanynudes.com',
      ['https://gotanynudes.com/?s={q}']), // verified: 12 cards
  SourceDef('hornyfans.to',
      ['https://hornyfans.to/search/?q={q}']), // verified: 24 cards
  SourceDef('hornyfap.tv',
      ['https://hornyfap.tv/search/?q={q}']), // verified: 20 cards
  SourceDef(
      'leak.xxx', ['https://leak.xxx/search/?q={q}']), // verified: 24 cards
  SourceDef('pimpbunny.com',
      ['https://pimpbunny.com/search/{slug}/']), // verified: 30 cards
  SourceDef('porn4fans.com',
      ['https://www.porn4fans.com/search/?q={q}']), // verified: 10 cards
  SourceDef(
      'porndd.com', ['https://porndd.com/search/?q={q}']), // verified: 22 cards
  SourceDef(
      'porntn.com', ['https://porntn.com/video/?q={q}']), // verified: 14 cards
  SourceDef('shareanynudes.com',
      ['https://shareanynudes.com/search/?q={q}']), // verified: 19 cards
  SourceDef('sheeshfans.com',
      ['https://sheeshfans.com/search/?q={q}']), // verified: 14 cards
  SourceDef(
      'thotflix.com', ['https://thotflix.com/?s={q}']), // verified: 12 cards
  SourceDef(
      'thothd.com', ['https://thothd.com/search/?q={q}']), // verified: 20 cards
  SourceDef(
      'thotslife.com', ['https://thotslife.com/?s={q}']), // verified: 16 cards
  SourceDef('tsthots.com',
      ['https://tsthots.com/search/?q={q}']), // verified: 23 cards
  SourceDef('ultrathots.com',
      ['https://ultrathots.com/search/?q={q}']), // verified: 23 cards
  SourceDef('viralxxxporn.com',
      ['https://viralxxxporn.com/search/?q={q}']), // verified: 16 cards
  SourceDef('www.3movs.com',
      ['https://www.3movs.com/search_videos/?q={q}']), // verified: 10 cards
  SourceDef('www.tube8.com',
      ['https://www.tube8.com/searches.html?q={q}']), // verified: 5 cards
  SourceDef(
      'x-tg.tube', ['https://x-tg.tube/search/?q={q}']), // verified: 38 cards
  SourceDef('xxbrits.com',
      ['https://www.xxbrits.com/search/?q={q}']), // verified: 21 cards
  SourceDef('xxthots.com',
      ['https://xxthots.com/search/?q={q}']), // verified: 15 cards
  // Re-added 2026-12-19 with per-site playback methods (streams.dart).
  SourceDef(
      'www.eporner.com',
      [
        'https://www.eporner.com/api/v2/video/search/?query={q}&per_page=30&thumbsize=big&order=top-weekly&gay=0&lq=0&format=json'
      ],
      primary: true), // verified: 29 cards, XHR hash method
  SourceDef('fullporner.com', ['https://fullporner.com/search?q={q}'],
      primary: true), // verified: 24 cards, player iframe method
  SourceDef('www.youjizz.com', ['https://www.youjizz.com/search/{slug}-1.html'],
      primary: true), // verified: 18 cards, dataEncodings
  SourceDef('thotchicks.com', ['https://thotchicks.com/?s={q}']),
  // verified: 20 cards, thotplay AES embed
  SourceDef('hornyleak.tv', ['https://www.hornyleak.tv/search/?q={q}']),
  // verified: 11 cards, hdplayer iframe chain
  SourceDef('influencersgonewild.com',
      ['https://influencersgonewild.com/?s={q}']), // verified: 12 cards
  SourceDef('leakporner.com', ['https://tv.leakporner.com/?s={q}']),
  // verified: 40 cards, kau API + vidara
  SourceDef('leakslove.com', ['https://leakslove.com/?s={q}']),
  // verified: 19 cards, lplaygo packed config
];

List<SourceDef> buildSources() => List.of(kSources);

const List<String> kCategories = [
  'Feet',
  'Footjob',
  'Femdom',
  'Slave',
  'Spit',
  'MILF',
];
