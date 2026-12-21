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

  /// Verified page-N template ({page}), real-request checked 2026-12-19:
  /// page 2 returned different real cards vs page 1. Null = page 1 only
  /// (evidence comment at that source).
  final String? pageTemplate;
  final bool primary;

  /// Some sites serve a reduced card set to mobile UA (pornone:
  /// 12 cards iPhone vs 36 desktop, verified 2026-12-20).
  final bool desktopUa;
  const SourceDef(
    this.host,
    this.templates, {
    this.primary = false,
    this.pageTemplate,
    this.desktopUa = false,
  });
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

  List<String> pageUrlsFor(String q, int page) {
    if (page <= 1) return urlsFor(q);
    final t = pageTemplate;
    if (t == null) return const [];
    final enc = Uri.encodeQueryComponent(q);
    var slug = q
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.isEmpty && q.trim().isNotEmpty) {
      slug = Uri.encodeComponent(q.trim().toLowerCase());
    }
    final plus = q.trim().replaceAll(RegExp(r'\s+'), '+');
    return [
      t
          .replaceAll('{q}', enc)
          .replaceAll('{slug}', slug)
          .replaceAll('{plus}', plus)
          .replaceAll('{page}', '$page'),
    ];
  }
}

const List<SourceDef> kSources = [
  SourceDef(
    'enwww.ifuqyou.com',
    ['https://enmob.ifuqyou.com/search/{slug}/'],
    primary: true,
    pageTemplate:
        'https://enmob.ifuqyou.com/search/{slug}/?mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 8 cards
  SourceDef(
    'watchporn.to',
    ['https://watchporn.to/search/{slug}'],
    primary: true,
    pageTemplate:
        'https://watchporn.to/search/{slug}?mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 39 cards
  SourceDef(
    'www.porngo.com',
    ['https://www.porngo.com/search/{slug}/'],
    primary: true,
    pageTemplate: 'https://www.porngo.com/search/{slug}/{page}/',
  ), // verified: 10 cards
  SourceDef(
    'www.porntrex.com',
    ['https://www.porntrex.com/search/{slug}/'],
    primary: true,
    pageTemplate: 'https://www.porntrex.com/search/{slug}/{page}/',
  ), // verified: 40 cards
  SourceDef(
    'www.redtube.com',
    ['https://www.redtube.com/?search={plus}'],
    primary: true,
    pageTemplate: 'https://www.redtube.com/?search={plus}&page={page}',
  ), // verified: 6 cards
  SourceDef(
    'www.tnaflix.com',
    ['https://www.tnaflix.com/search.php?what={plus}'],
    primary: true,
    pageTemplate: 'https://www.tnaflix.com/search?what={plus}&page={page}',
  ), // verified: 23 cards
  SourceDef(
    'www.whoreshub.com',
    ['https://www.whoreshub.com/search/{slug}/'],
    primary: true,
    pageTemplate:
        'https://www.whoreshub.com/search/{slug}/?mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 17 cards
  SourceDef(
    'www.xnxx.com',
    ['https://www.xnxx.com/search/{slug}'],
    primary: true,
    pageTemplate: 'https://www.xnxx.com/search/{slug}/{page}',
  ), // verified: 24 cards
  SourceDef(
    'www.youporn.com',
    ['https://www.youporn.com/search/?query={plus}'],
    primary: true,
    pageTemplate: 'https://www.youporn.com/search/?query={plus}&page={page}',
  ), // verified: 7 cards
  SourceDef(
    'x-fetish.tube',
    ['https://x-fetish.tube/search/{slug}/'],
    primary: true,
    pageTemplate: 'https://x-fetish.tube/search/{slug}/{page}/',
  ), // verified: 34 cards
  SourceDef(
    'findhername.net',
    ['https://findhername.net/search/?q={q}'],
    pageTemplate:
        'https://findhername.net/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 20 cards
  SourceDef(
    'gotanynudes.com',
    ['https://gotanynudes.com/?s={q}'],
    pageTemplate: 'https://gotanynudes.com/page/{page}/?s={q}',
  ), // verified: 12 cards
  SourceDef(
    'hornyfans.to',
    ['https://hornyfans.to/search/?q={q}'],
    pageTemplate:
        'https://hornyfans.to/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 24 cards
  SourceDef(
    'hornyfap.tv',
    ['https://hornyfap.tv/search/?q={q}'],
    pageTemplate:
        'https://hornyfap.tv/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 20 cards
  SourceDef(
    'leak.xxx',
    ['https://leak.xxx/search/?q={q}'],
    pageTemplate:
        'https://leak.xxx/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 24 cards
  // page1 only: 403 from VM, pagination unverifiable
  SourceDef('pimpbunny.com', [
    'https://pimpbunny.com/search/{slug}/',
  ]), // verified: 30 cards
  SourceDef(
    'porn4fans.com',
    ['https://www.porn4fans.com/search/?q={q}'],
    pageTemplate:
        'https://www.porn4fans.com/search/?q={q}&mode=async&function=get_block&block_id=custom_list_videos_videos_list_search_result&from_videos={page}',
  ), // verified: 10 cards
  SourceDef(
    'porndd.com',
    ['https://porndd.com/search/?q={q}'],
    pageTemplate:
        'https://porndd.com/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 22 cards
  SourceDef(
    'porntn.com',
    ['https://porntn.com/video/?q={q}'],
    pageTemplate:
        'https://porntn.com/video/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 14 cards
  SourceDef(
    'shareanynudes.com',
    ['https://shareanynudes.com/search/?q={q}'],
    pageTemplate:
        'https://shareanynudes.com/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 19 cards
  SourceDef(
    'sheeshfans.com',
    ['https://sheeshfans.com/search/?q={q}'],
    pageTemplate:
        'https://sheeshfans.com/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 14 cards
  SourceDef(
    'thotflix.com',
    ['https://thotflix.com/?s={q}'],
    pageTemplate: 'https://thotflix.com/page/{page}/?s={q}',
  ), // verified: 12 cards
  SourceDef(
    'thothd.com',
    ['https://thothd.com/search/?q={q}'],
    pageTemplate:
        'https://thothd.com/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 20 cards
  SourceDef(
    'thotslife.com',
    ['https://thotslife.com/?s={q}'],
    pageTemplate: 'https://thotslife.com/page/{page}/?s={q}',
  ), // verified: 16 cards
  SourceDef(
    'tsthots.com',
    ['https://tsthots.com/search/?q={q}'],
    pageTemplate:
        'https://tsthots.com/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 23 cards
  // page1 only: 403 from VM, pagination unverifiable
  SourceDef('ultrathots.com', [
    'https://ultrathots.com/search/?q={q}',
  ]), // verified: 23 cards
  SourceDef(
    'viralxxxporn.com',
    ['https://viralxxxporn.com/search/?q={q}'],
    pageTemplate:
        'https://viralxxxporn.com/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 16 cards
  SourceDef(
    'www.3movs.com',
    ['https://www.3movs.com/search_videos/?q={q}'],
    pageTemplate:
        'https://www.3movs.com/search_videos/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 10 cards
  SourceDef(
    'www.tube8.com',
    ['https://www.tube8.com/searches.html?q={q}'],
    pageTemplate: 'https://www.tube8.com/searches.html/?q={q}&page={page}',
  ), // verified: 5 cards
  SourceDef(
    'x-tg.tube',
    ['https://x-tg.tube/search/{slug}/'],
    pageTemplate: 'https://x-tg.tube/search/{slug}/{page}/',
  ), // VXTUBE route, live 2026-12-21: 40 cards p1/p2/p3, 0 overlap;
  // old /search/?q= pagination returned byte-identical page 1
  SourceDef(
    'xxbrits.com',
    ['https://www.xxbrits.com/search/?q={q}'],
    pageTemplate:
        'https://www.xxbrits.com/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 21 cards
  SourceDef(
    'xxthots.com',
    ['https://xxthots.com/search/?q={q}'],
    pageTemplate:
        'https://xxthots.com/search/?q={q}&mode=async&function=get_block&block_id=list_videos_videos_list_search_result&from_videos={page}&q={q}',
  ), // verified: 15 cards
  // Re-added 2026-12-19 with per-site playback methods (streams.dart).
  SourceDef(
    'www.eporner.com',
    [
      'https://www.eporner.com/api/v2/video/search/?query={q}&per_page=30&thumbsize=big&order=top-weekly&gay=0&lq=0&format=json',
    ],
    primary: true,
    pageTemplate:
        'https://www.eporner.com/api/v2/video/search/?query={q}&per_page=30&page={page}&thumbsize=big&order=top-weekly&gay=0&lq=0&format=json',
  ), // verified: 29 cards, XHR hash method
  SourceDef(
    'fullporner.com',
    ['https://fullporner.com/search?q={q}'],
    primary: true,
    pageTemplate: 'https://fullporner.com/search?q={q}&p={page}',
  ), // verified: 24 cards, player iframe method
  SourceDef(
    'www.youjizz.com',
    ['https://www.youjizz.com/search/{slug}-1.html'],
    primary: true,
    pageTemplate: 'https://www.youjizz.com/search/{slug}-{page}.html',
  ), // verified: 18 cards, dataEncodings
  SourceDef(
    'thotchicks.com',
    ['https://thotchicks.com/?s={q}'],
    pageTemplate: 'https://thotchicks.com/search/{slug}/page/{page}/',
  ),
  // verified: 20 cards, thotplay AES embed
  // page1 only: no pagination holder in HTML even broad query, ajax 404, slug /2/ 404
  SourceDef('hornyleak.tv', ['https://www.hornyleak.tv/search/?q={q}']),
  // verified: 11 cards, hdplayer iframe chain
  SourceDef(
    'influencersgonewild.com',
    ['https://influencersgonewild.com/?s={q}'],
    pageTemplate: 'https://influencersgonewild.com/page/{page}/?s={q}',
  ), // verified: 12 cards
  SourceDef('leakporner.com', [
    'https://tv.leakporner.com/?s={q}',
  ], pageTemplate: 'https://tv.leakporner.com/page/{page}/?s={q}'),
  // verified: 40 cards, kau API + vidara
  SourceDef('leakslove.com', [
    'https://leakslove.com/?s={q}',
  ], pageTemplate: 'https://leakslove.com/page/{page}/?s={q}'),
  // verified: 19 cards, lplaygo packed config
  // Added 2026-12-20, each checked with real requests (notes files):
  SourceDef(
    'pornone.com',
    ['https://pornone.com/search?q={q}'],
    primary: true,
    desktopUa: true,
    pageTemplate: 'https://pornone.com/search/{page}?q={q}',
  ), // 35 cards, vid2 signed mp4, playback verified from VM
  SourceDef(
    'www.fpo.xxx',
    ['https://www.fpo.xxx/search/{slug}/'],
    primary: true,
    pageTemplate: 'https://www.fpo.xxx/search/{slug}/?from_videos={page}',
  ), // 24 cards data-original thumbs, KVS get_file, user-verified playback
  SourceDef(
    'www.thepornbang.com',
    ['https://www.thepornbang.com/search/{slug}/'],
    primary: true,
    pageTemplate: 'https://www.thepornbang.com/search/{slug}/{page}/',
  ), // 24 cards, KVS get_stream, user-verified playback
  SourceDef(
    'allpornstream.com',
    ['https://allpornstream.com/posts?search={q}'],
    primary: true,
    pageTemplate: 'https://allpornstream.com/posts?search={q}&page={page}',
  ), // 24 JSON-LD cards, mixdrop/streamtape mirrors, user-verified
  SourceDef(
    'feettube.net',
    ['https://feettube.net/tag/{slug}/'],
    primary: true,
    pageTemplate: 'https://feettube.net/tag/{slug}/page/{page}/',
  ), // tag/studio listings carry time_dur (search template does not);
  // 64 cards/page, xtremestream HLS + AES-segment playback
  // Added 2026-12-21 from VXTUBE (its "straight" source):
  SourceDef(
    'x-x-x.tube',
    ['https://x-x-x.tube/search/{slug}/'],
    primary: true,
    pageTemplate: 'https://x-x-x.tube/search/{slug}/{page}/',
  ), // live: 36 cards p1/p2/p3 0 overlap, gibberish 0, KVS get_file
  // probe 206 video/mp4 after root+page cookie warmup (VXTUBE method)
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
