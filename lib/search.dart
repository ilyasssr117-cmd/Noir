import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as hp;

import 'cache.dart';
import 'models.dart';
import 'net.dart';
import 'sources.dart';

/// HTML parsing is CPU heavy (a search page can be 1 MB of markup). It runs
/// on a short-lived isolate so scrolling and animations never stall.
Future<List<VideoItem>> _parseAsync(
  String body,
  String pageUrl,
  String query,
) => Isolate.run(() => SearchParser.parse(body, pageUrl, query));

/// A result is shown ONLY if it has a real thumbnail AND a real duration —
/// anything without minutes is dropped, which also kills language links,
/// nav, footer and category cards.
abstract final class SearchParser {
  static const _noResult = [
    'no results found',
    'no result found',
    'no results for',
    'no results were found',
    'no results.',
    'no search results',
    'no matches found',
    'no matches for',
    '0 results',
    'nothing found',
    'nothing was found',
    'no videos found',
    'no video found',
    'no videos for',
    'no video match',
    'no videos match',
    'no content here',
    "couldn't find what you were looking for",
    'could not find what you were looking for',
    'aucun résultat',
    'sin resultados',
    'keine ergebnisse',
    'nenhum resultado',
    'nessun risultato',
    'geen resultaten',
    'ничего не найдено',
    'لا توجد نتائج',
    'لا توجد فيديوهات',
    'لم يتم العثور',
  ];
  static const _junkTitle = [
    'change to',
    'change language',
    'select language',
    'language:',
    'sign in',
    'log in',
    'sign up',
    'register',
    'home',
    'categories',
    'category',
    'tags',
    'models',
    'channels',
    'pornstars',
    'community',
    'upload',
    'premium',
    'live cams',
    'webcams',
    'dating',
    'games',
    'recommended',
    'related videos',
    'trending',
    'popular',
    'random',
    'suggested',
    'you may also like',
    'more videos',
    'next page',
    'previous',
    'cookie',
    'privacy',
    'terms',
    'dmca',
    'contact',
  ];
  static const _junkPath = [
    '/tag/',
    '/tags/',
    '/category/',
    '/categories/',
    '/model/',
    '/models/',
    '/channel/',
    '/channels/',
    '/pornstar',
    '/playlist',
    '/user/',
    '/users/',
    '/profile',
    '/login',
    '/signup',
    '/register',
    '/language',
    '/lang/',
    '/change-language',
    '/live',
    '/cams',
    '/dating',
    '/games',
    '/premium',
    '/upload',
    '/community',
    '/forum',
    '/search',
    '/sitemap',
  ];

  /// ---- Smart search scoring (user, 2026-12-22) ----
  ///
  /// Sites return intruders (same surname, different person) AND real
  /// hits whose title never mentions the query (performer is a cast
  /// member / channel owner). Strict title filtering would lose the
  /// real hits, so nothing is deleted: results are SCORED and tiered.
  ///
  ///   Score = 40*channelOrPerformerMatch
  ///         + 30*fullNameInUrlOrTags
  ///         + 20*fullNameInTitle
  ///         + min(30, 15*(sourcesCount-1))   // consensus, capped
  ///         + 10*clamp(sourceTrust, 0, 1)
  ///         - 35*nameConflict   // same last name, different first,
  ///                             // and no channel/url match
  ///         - 25*noSignalAtAll
  ///
  /// Tiers: >=50 confirmed, 20-49 probable, <20 tail (shown last,
  /// never dropped). sourcesCount is counted AFTER dedupe by
  /// normalized title + exact duration, distinct hosts only, so one
  /// site mirroring itself cannot inflate consensus.
  static List<String> _tokens(String raw) {
    var v = raw.toLowerCase();
    try {
      v = Uri.decodeComponent(v);
    } catch (_) {}
    return v
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((t) => t.isNotEmpty)
        .toList();
  }

  /// Name normalization: spaces/dashes/underscores/dots vanish, so
  /// "mew slut", "mew-slut" and "mewslut" are the same name.
  static String _norm(String raw) => _tokens(raw).join();

  static bool _fullMatch(String field, List<String> qTokens, String qNorm) {
    if (field.isEmpty || qNorm.isEmpty) return false;
    if (_norm(field).contains(qNorm)) return true;
    final ft = _tokens(field).toSet();
    return qTokens.every(ft.contains);
  }

  static bool _anySignal(String field, List<String> qTokens) {
    if (field.isEmpty) return false;
    final ft = _tokens(field).toSet();
    final fn = _norm(field);
    return qTokens.any((w) => ft.contains(w) || fn.contains(w));
  }

  /// Initial per-host trust in [0,1]: how clean that source's own
  /// search proved in live checks. Random-fallback hosts (gibberish
  /// returns a popular list) sit lowest; direct-mp4 sources highest.
  /// A starting table, meant to be tuned from real performance.
  static double sourceTrust(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (_randomFallbackHosts.any(host.endsWith)) return 0.2;
    if (host.contains('allpornstream') || host.contains('feettube')) {
      return 0.5;
    }
    if (host.contains('pornone') ||
        host.contains('fpo.xxx') ||
        host.contains('thepornbang') ||
        host.contains('watchporn') ||
        host.contains('ifuqyou') ||
        host.contains('eporner') ||
        host.contains('youjizz')) {
      return 0.9;
    }
    return 0.7;
  }

  /// The formula above for one item. [sourcesCount] = distinct hosts
  /// that returned this same video (title+duration) for this query.
  static int smartScore(
    VideoItem v,
    String query, {
    int sourcesCount = 1,
    double? trust,
  }) {
    final qTokens = _tokens(query);
    if (qTokens.isEmpty) return 1;
    final qNorm = qTokens.join();
    final channelMatch = _fullMatch(v.channel, qTokens, qNorm);
    final urlTagsMatch =
        _fullMatch(v.url, qTokens, qNorm) || _fullMatch(v.tags, qTokens, qNorm);
    final titleMatch = _fullMatch(v.title, qTokens, qNorm);
    final signal =
        channelMatch ||
        urlTagsMatch ||
        titleMatch ||
        _anySignal(v.title, qTokens) ||
        _anySignal(v.url, qTokens) ||
        _anySignal(v.channel, qTokens) ||
        _anySignal(v.tags, qTokens);
    // Name conflict: "Mia Steele" for query "Valerica Steele" — same
    // last name token, a different token right before it, first name
    // nowhere, and no explicit channel/url match to excuse it.
    var conflict = false;
    if (qTokens.length >= 2 && !channelMatch && !urlTagsMatch) {
      final first = qTokens.first, last = qTokens.last;
      final fields = [v.title, v.url, v.channel, v.tags];
      final firstSeen = fields.any((f) => _anySignal(f, [first]));
      if (!firstSeen) {
        for (final f in fields) {
          final ft = _tokens(f);
          for (var i = 1; i < ft.length; i++) {
            if (ft[i] == last && ft[i - 1] != first) conflict = true;
          }
        }
      }
    }
    final consensus = sourcesCount <= 1
        ? 0
        : (15 * (sourcesCount - 1)).clamp(0, 30);
    final trustBonus = 10 * (trust ?? sourceTrust(v.url)).clamp(0.0, 1.0);
    final total =
        (channelMatch ? 40 : 0) +
        (urlTagsMatch ? 30 : 0) +
        (titleMatch ? 20 : 0) +
        consensus +
        trustBonus -
        (conflict ? 35 : 0) -
        (signal ? 0 : 25);
    return total.round();
  }

  /// 0 = confirmed (>=50), 1 = probable (20-49), 2 = tail (<20).
  static int tierOf(int score) => score >= 50 ? 0 : (score >= 20 ? 1 : 2);

  /// Exact-phrase-in-title tiebreak inside a tier (ordering only,
  /// not part of the score): "Diva Nisrin" leads "Nisrin meets diva".
  static bool _exactPhrase(VideoItem v, String query) {
    final q = _tokens(query);
    if (q.length < 2) return false;
    final t = _tokens(v.title);
    for (var i = 0; i + q.length <= t.length; i++) {
      var ok = true;
      for (var j = 0; j < q.length; j++) {
        if (t[i + j] != q[j]) ok = false;
      }
      if (ok) return true;
    }
    return false;
  }

  /// Distinct-host count per video identity (normalized title +
  /// exact duration) across [items] — consensus input, post-dedupe.
  static Map<String, int> consensusCounts(Iterable<VideoItem> items) {
    final hosts = <String, Set<String>>{};
    for (final v in items) {
      if (v.titleKey.isEmpty) continue;
      final host = Uri.tryParse(v.url)?.host.toLowerCase() ?? v.url;
      hosts.putIfAbsent('${v.titleKey}|${v.seconds}', () => {}).add(host);
    }
    return {for (final e in hosts.entries) e.key: e.value.length};
  }

  /// Rescore [items] with consensus from the whole list, then order
  /// by tier, exact phrase, score, arrival. Nothing is removed.
  static List<VideoItem> rankBatch(
    List<VideoItem> items,
    String query, {
    Map<String, int>? countsOverride,
  }) {
    if (query.trim().isEmpty) return items;
    // countsOverride: consensus measured BEFORE dedupe (distinct
    // hosts per title+duration); without it counts come from items.
    final counts = countsOverride ?? consensusCounts(items);
    final scored = <(int, VideoItem)>[
      for (var i = 0; i < items.length; i++)
        (
          i,
          items[i].copyWith(
            score: smartScore(
              items[i],
              query,
              sourcesCount:
                  counts['${items[i].titleKey}|${items[i].seconds}'] ?? 1,
            ),
          ),
        ),
    ];
    scored.sort((a, b) {
      final tier = tierOf(a.$2.score).compareTo(tierOf(b.$2.score));
      if (tier != 0) return tier;
      final exact = (_exactPhrase(b.$2, query) ? 1 : 0).compareTo(
        _exactPhrase(a.$2, query) ? 1 : 0,
      );
      if (exact != 0) return exact;
      final byScore = b.$2.score.compareTo(a.$2.score);
      return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
    });
    return [for (final e in scored) e.$2];
  }

  /// Relevance for one card/item against [query].
  ///
  /// With 2+ significant words EVERY word must hit (title + decoded URL,
  /// feet/foot synonym per word): "diva nisrin" must not pass a generic
  /// "diva" video that has nothing to do with "nisrin". One significant
  /// word behaves as before (Home categories are single-word).
  static bool relevant(String title, String url, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    // Unicode-aware words: an Arabic (or any non-Latin) query must match
    // literally. Splitting on [^a-z0-9] used to yield zero words for such
    // queries and let every random/popular card through.
    // EVERY query word must match, short words and stop words
    // included: no word is silently dropped.
    final words = q
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();
    var decodedUrl = url.toLowerCase();
    try {
      decodedUrl = Uri.decodeComponent(decodedUrl);
    } catch (_) {}
    final hay = '${title.toLowerCase()} $decodedUrl';
    if (words.isEmpty) {
      // Symbol-only query: require the literal text, never pass all.
      return hay.contains(q);
    }
    final tokens = hay
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((t) => t.isNotEmpty)
        .toSet();
    bool wordHit(String w) {
      if (tokens.contains(w)) return true;
      // Brand/concatenated tokens: a >=4-char word at a token edge
      // counts (feet in loveherfeet, foot in footjob), but a word
      // buried mid-token does not (art must not match party).
      if (w.length >= 4) {
        for (final t in tokens) {
          if (t.startsWith(w) || t.endsWith(w)) return true;
        }
      }
      return false;
    }

    bool hit(String w) =>
        wordHit(w) ||
        (w == 'feet' && wordHit('foot')) ||
        (w == 'foot' && wordHit('feet'));
    return words.every(hit);
  }

  /// Page-overlap protection (GPT merge): drop items already seen on
  /// earlier pages of the same source/query.
  static List<VideoItem> onlyNewPageItems(
    List<VideoItem> previouslySeen,
    List<VideoItem> current,
  ) {
    final urls = previouslySeen.map((v) => v.key).toSet();
    final titles = previouslySeen
        .map((v) => '${v.titleKey}|${v.seconds}')
        .toSet();
    return current.where((v) {
      final titleIdentity = '${v.titleKey}|${v.seconds}';
      return !urls.contains(v.key) &&
          (v.titleKey.isEmpty || !titles.contains(titleIdentity));
    }).toList();
  }

  /// Hosts live-verified 2026-12-21 to return a RANDOM fallback list
  /// for a gibberish query with NO no-result marker anywhere on the
  /// page (sheeshfans: 20 raw cards, thepornbang: 20 raw cards, both
  /// status 200, headings echo the gibberish). For these two hosts
  /// only, a page where nothing is title-relevant is the specific
  /// no-result detection. Every other source is trusted as-is.
  static const _randomFallbackHosts = {'sheeshfans.com', 'thepornbang.com'};

  /// Smart search rule (user, 2026-12-21): trust the site's own
  /// search across ALL sources — it returns content-matching videos
  /// whose titles may not contain the query words at all (example:
  /// 'arab mistress' on x-fetish.tube returns "Mistress Sophia
  /// Sahara", "Young Goddess Club - Arabian Goddess"; the old
  /// page-level title gate dropped the whole page). Title mismatch
  /// NEVER drops a card or a page. The ONLY exclusions: an explicit
  /// no-result-found page, an empty response, and the two evidenced
  /// random-fallback hosts above. Gibberish evidence 2026-12-21:
  /// every other source returns 0 cards or a strong no-result
  /// marker for 'zzxqwvkj', and no strong marker appears on any
  /// source's real 'feet' page. Thumbnail and >=30s gates always
  /// apply before this; exact matches still order first via smartScore tiers.
  static List<VideoItem> _trustSiteResults(
    List<VideoItem> items,
    String query, {
    bool noResultPage = false,
    String pageUrl = '',
  }) {
    if (noResultPage) return const [];
    if (items.isEmpty || query.trim().isEmpty) return items;
    final host = Uri.tryParse(pageUrl)?.host.toLowerCase() ?? '';
    if (_randomFallbackHosts.any(host.endsWith) &&
        !items.any((v) => relevant(v.title, v.url, query))) {
      return const [];
    }
    return items;
  }

  /// Cache seed, applied BEFORE first paint only: displayable items
  /// are trusted (smart search — no title dropping) and ordered by
  /// smart-score tier (confirmed, probable, tail). Scores are
  /// recomputed because disk-cache items carry score 0 (not
  /// persisted). Ties keep cached order. After first paint nothing
  /// reorders: late arrivals append below.
  static List<VideoItem> prepareSeed(List<VideoItem> items, String query) {
    final displayable = items.where(isDisplayableResult).toList();
    final trusted = _trustSiteResults(displayable, query).toSet();
    final kept = [
      for (final v in items)
        if (trusted.contains(v)) v,
    ];
    // Tiered smart-score order for first paint; tail sinks, nothing
    // is dropped. After first paint nothing reorders.
    return rankBatch(kept, query);
  }

  static bool _junk(String title, String url) {
    final t = title.toLowerCase().trim();
    if (t.length < 4) return true;
    if (_junkTitle.any(
      (j) => t == j || t.startsWith('$j ') || t.startsWith('$j:'),
    )) {
      return true;
    }
    final u = url.toLowerCase();
    if (_junkPath.any(u.contains)) return true;
    if (u.contains('lang=') || u.contains('/xx/') || u.endsWith('/xx')) {
      return true;
    }
    return false;
  }

  static String _thumb(Element img, String pageUrl) {
    for (final attr in [
      'data-src',
      'data-original',
      'data-thumb',
      'data-lazy-src',
      'src',
    ]) {
      var v = (img.attributes[attr] ?? '').trim();
      if (v.isEmpty || v.startsWith('data:')) continue;
      if (v.startsWith('//')) v = 'https:$v';
      if (v.startsWith('/')) {
        try {
          v = Uri.parse(pageUrl).resolve(v).toString();
        } catch (_) {
          continue;
        }
      }
      final l = v.toLowerCase();
      if (!l.startsWith('http')) continue;
      if (l.contains('blank') ||
          l.contains('placeholder') ||
          l.contains('logo') ||
          l.contains('avatar') ||
          l.contains('1x1') ||
          l.endsWith('.svg')) {
        continue;
      }
      return v;
    }
    return '';
  }

  /// Duration from the card itself: anchor text, then ancestors,
  /// but never a huge container (that would borrow a neighbour's time).
  /// Formats: "12:46", "1:02:03", "12min", "12 min", "1h 5m".
  static int _cardDuration(Element a) {
    Element? el = a;
    for (var i = 0; i < 5 && el != null; i++) {
      final text = el.text.replaceAll(RegExp(r'\s+'), ' ');
      if (text.length <= 700) {
        final s = parseDuration(text);
        if (s >= 30) return s;
      }
      el = el.parent;
    }
    return 0;
  }

  /// Title: anchor title / img alt first; some tubes (xnxx, redtube) put
  /// the title in a sibling link inside the same card.
  static String _cardTitle(Element a, Element img) {
    var title = (a.attributes['title'] ?? img.attributes['alt'] ?? '')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (title.length >= 4) return title;
    Element? el = a.parent;
    for (var i = 0; i < 4 && el != null; i++) {
      final text = el.text.replaceAll(RegExp(r'\s+'), ' ');
      if (text.length <= 700) {
        for (final link in el.querySelectorAll('a[href]')) {
          final lt = (link.attributes['title'] ?? link.text).trim().replaceAll(
            RegExp(r'\s+'),
            ' ',
          );
          if (lt.length > title.length) title = lt;
        }
        if (title.length >= 4) return title;
      }
      el = el.parent;
    }
    return title;
  }

  /// Channel/performer + tag names from the card around [a]: links to
  /// model/channel/pornstar/user pages and tag/category pages inside
  /// the smallest bounded ancestor. Bounded like _cardDuration so a
  /// neighbour card's performer is never borrowed.
  static (String, String) _cardSignals(Element a) {
    Element? el = a.parent;
    for (var i = 0; i < 4 && el != null; i++) {
      final text = el.text.replaceAll(RegExp(r'\s+'), ' ');
      if (text.length <= 700 && el.querySelectorAll('img').length <= 2) {
        final channel = <String>[];
        final tags = <String>[];
        for (final link in el.querySelectorAll('a[href]')) {
          final href = (link.attributes['href'] ?? '').toLowerCase();
          final label = link.text.trim().replaceAll(RegExp(r'\s+'), ' ');
          final slug =
              href.split('/').where((e) => e.isNotEmpty).lastOrNull ?? '';
          final value = label.length >= 2 ? label : slug;
          if (value.isEmpty) continue;
          if (href.contains('/model') ||
              href.contains('/channel') ||
              href.contains('/pornstar') ||
              href.contains('/performer') ||
              href.contains('/user/') ||
              href.contains('/profile')) {
            channel.add(value);
          } else if (href.contains('/tag') || href.contains('/categor')) {
            tags.add(value);
          }
        }
        if (channel.isNotEmpty || tags.isNotEmpty) {
          return (channel.join(' '), tags.join(' '));
        }
      }
      el = el.parent;
    }
    return ('', '');
  }

  static List<VideoItem> parse(String body, String pageUrl, String query) {
    // Explicit no-result marker = the page is excluded, however many
    // fallback cards it carries. Strong markers only: live check
    // 2026-12-21 found none of them on any source's real 'feet' page,
    // while gibberish pages that return random cards carry one
    // (pornone, leakporner, leakslove, thothd, tsthots, viralxxxporn,
    // pimpbunny). Host-specific signals, same live check:
    // - leak.xxx / 3movs: KVS 'there is no data in this list' above a
    //   Top/Most-Viewed fallback (absent on their 'feet' pages; the
    //   phrase is NOT global — porndd/xxthots show it for an empty
    //   sort tab on real result pages).
    // - hornyfap / shareanynudes: gibberish heading is 'Top Videos
    //   Today' with no 'Videos for:' heading (real pages have it).
    final low = body.toLowerCase();
    final host = Uri.tryParse(pageUrl)?.host.toLowerCase() ?? '';
    final noResult =
        _noResult.any(low.contains) ||
        ((host.endsWith('leak.xxx') || host.endsWith('3movs.com')) &&
            low.contains('there is no data in this list')) ||
        ((host.endsWith('hornyfap.tv') || host.endsWith('shareanynudes.com')) &&
            low.contains('top videos today') &&
            !low.contains('videos for:'));
    if (body.trimLeft().startsWith('{')) {
      return _parseJson(body, pageUrl, query);
    }
    if (pageUrl.contains('allpornstream.com')) {
      return _parseAllPornStream(body, pageUrl, query);
    }
    final doc = hp.parse(body);
    final out = <VideoItem>[];
    final seen = <String>{};
    for (final a in doc.querySelectorAll('a[href]')) {
      final href = a.attributes['href'] ?? '';
      if (href.isEmpty ||
          href.startsWith('#') ||
          href.startsWith('javascript')) {
        continue;
      }
      // Scan every img in the anchor: pornone/thepornbang put an SVG
      // icon (hd.svg / spinner f3.svg) before the real thumbnail, so
      // first-img-only dropped every card (live-verified 2026-12-21).
      Element? img;
      var thumb = '';
      for (final candidate in a.querySelectorAll('img')) {
        thumb = _thumb(candidate, pageUrl);
        if (thumb.isNotEmpty) {
          img = candidate;
          break;
        }
      }
      if (img == null || thumb.isEmpty) continue; // no thumbnail
      final seconds = _cardDuration(a);
      if (seconds < 30) continue; // no minutes -> drop
      var title = _cardTitle(a, img);
      title = title
          .replaceAll(RegExp(r'\b\d{1,2}:[0-5]\d(?::[0-5]\d)?\b'), '')
          .trim();
      String url;
      try {
        url = Uri.parse(pageUrl).resolve(href).toString();
      } catch (_) {
        continue;
      }
      if (_junk(title, url)) continue;
      final (channel, tags) = _cardSignals(a);
      var item = VideoItem(
        title: title,
        url: url,
        thumb: thumb,
        seconds: seconds,
        referer: pageUrl,
        channel: channel,
        tags: tags,
      );
      item = item.copyWith(score: smartScore(item, query));
      if (seen.add(item.key)) out.add(item);
      if (out.length >= 40) break;
    }
    return _trustSiteResults(
      out,
      query,
      noResultPage: noResult,
      pageUrl: pageUrl,
    );
  }

  /// allpornstream: cards live in the Next.js RSC payload as escaped
  /// JSON-LD VideoObject entries (url/name/thumbnailUrl/duration PT).
  /// Preview mp4s on the page are never candidates.
  static List<VideoItem> _parseAllPornStream(
    String body,
    String pageUrl,
    String query,
  ) {
    final flat = body
        .replaceAll(r'\\"', '"')
        .replaceAll(r'\"', '"')
        .replaceAll(r'\/', '/');
    final out = <VideoItem>[];
    final seen = <String>{};
    final re = RegExp(
      r'"@type":"VideoObject","@id":"(https://allpornstream\.com/post/[^"]+)"'
      r'.*?"name":"((?:[^"\\]|\\.)*)"'
      r'.*?"thumbnailUrl":\["([^"]+)"'
      r'.*?"duration":"PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?"',
      dotAll: true,
    );
    for (final m in re.allMatches(flat)) {
      final url = m.group(1)!;
      var title = m.group(2)!;
      try {
        title = jsonDecode('"$title"').toString();
      } catch (_) {}
      title = title.trim();
      final thumb = m.group(3)!;
      final seconds =
          (int.tryParse(m.group(4) ?? '') ?? 0) * 3600 +
          (int.tryParse(m.group(5) ?? '') ?? 0) * 60 +
          (int.tryParse(m.group(6) ?? '') ?? 0);
      if (title.isEmpty || thumb.isEmpty || seconds < 30) continue;
      if (_junk(title, url)) continue;
      var item = VideoItem(
        title: title,
        url: url,
        thumb: thumb,
        seconds: seconds,
        referer: pageUrl,
      );
      item = item.copyWith(score: smartScore(item, query));
      if (seen.add(item.key)) out.add(item);
      if (out.length >= 40) break;
    }
    return _trustSiteResults(
      out,
      query,
      noResultPage: _noResult.any(body.toLowerCase().contains),
      pageUrl: pageUrl,
    );
  }

  static List<VideoItem> _parseJson(String body, String pageUrl, String query) {
    try {
      final j = jsonDecode(body);
      final list = (j['videos'] ?? j['results'] ?? []) as List;
      final out = <VideoItem>[];
      for (final v in list) {
        if (v is! Map) continue;
        final title = (v['title'] ?? '').toString().trim();
        final url = (v['url'] ?? v['link'] ?? '').toString();
        final thumb =
            (v['default_thumb']?['src'] ?? v['thumb'] ?? v['thumbnail'] ?? '')
                .toString();
        final seconds = parseDuration(
          (v['length_min'] ?? v['duration'] ?? v['length'] ?? '').toString(),
        );
        if (title.isEmpty ||
            url.isEmpty ||
            thumb.trim().isEmpty ||
            seconds < 30) {
          continue;
        }
        if (_junk(title, url)) continue;
        String field(List<String> keys) {
          for (final k in keys) {
            final val = v[k];
            if (val is List && val.isNotEmpty) return val.join(' ');
            if (val != null && val.toString().trim().isNotEmpty) {
              return val.toString().trim();
            }
          }
          return '';
        }

        var item = VideoItem(
          title: title,
          url: url,
          thumb: thumb,
          seconds: seconds,
          referer: pageUrl,
          channel: field([
            'channel',
            'uploader',
            'performer',
            'model',
            'models',
            'pornstars',
            'actors',
          ]),
          tags: field(['tags', 'categories', 'keywords']),
        );
        item = item.copyWith(score: smartScore(item, query));
        out.add(item);
      }
      return _trustSiteResults(out, query, pageUrl: pageUrl);
    } catch (_) {
      return const [];
    }
  }
}

class _Entry {
  _Entry(this.items, this.at);
  final List<VideoItem> items;
  final DateTime at;
  bool get fresh => DateTime.now().difference(at) < Search.ttl;
}

/// Order-stable result merger.
///
/// Once an item is displayed its position NEVER changes: late sources
/// append below existing items only. Smart-score tier ordering
/// (confirmed, probable, tail) happens only inside the first batch,
/// before first paint, and inside each later batch before it is
/// appended — a late confirmed hit never jumps above what is shown,
/// and page 1 stays exactly where the user left it.
class StableResults {
  StableResults([List<VideoItem> seed = const [], this.query = '']) {
    for (final v in dedupeBatch(seed)) {
      _add(v);
    }
    _painted = _items.isNotEmpty;
  }

  /// Query for smart scoring; empty keeps legacy preset-score order.
  final String query;

  static const maxItems = 240;
  final List<VideoItem> _items = [];
  final Set<String> _keys = {};
  final Set<String> _titles = {};
  bool _painted = false;

  List<VideoItem> get items => List.unmodifiable(_items);
  bool get isEmpty => _items.isEmpty;

  /// Download-friendliness of the copy's source (higher = better):
  /// direct signed mp4 / unrestricted first, mirror-embed and
  /// encrypted-segment sources last. Unknown hosts sit in the middle;
  /// ties keep arrival order (one copy kept either way).
  static int sourceRank(VideoItem v) {
    final host = Uri.tryParse(v.url)?.host.toLowerCase() ?? '';
    if (host.contains('allpornstream') || host.contains('feettube')) {
      return 0; // mirror embeds / AES segments: most restricted
    }
    if (host.contains('fullporner') ||
        host.contains('thotchicks') ||
        host.contains('hornyleak') ||
        host.contains('leakporner') ||
        host.contains('leakslove')) {
      return 1; // token/short-TTL extraction
    }
    if (host.contains('pornone') ||
        host.contains('fpo.xxx') ||
        host.contains('thepornbang') ||
        host.contains('watchporn') ||
        host.contains('ifuqyou') ||
        host.contains('eporner') ||
        host.contains('youjizz')) {
      return 3; // direct mp4, fast unrestricted download
    }
    return 2;
  }

  /// Cross-site dedupe within one not-yet-displayed batch: same
  /// normalized title AND exactly same duration, OR a 100% title
  /// match, is the same video — keep the best copy (sourceRank,
  /// then score, then arrival). Displayed items are never touched:
  /// a later duplicate is dropped by _add, never swapped in.
  static List<VideoItem> dedupeBatch(List<VideoItem> batch) {
    final best = <String, (int, VideoItem)>{};
    final order = <String>[];
    for (var i = 0; i < batch.length; i++) {
      final v = batch[i];
      if (v.titleKey.isEmpty) {
        order.add('#$i');
        best['#$i'] = (i, v);
        continue;
      }
      // 100% title match dedupes regardless of duration; the
      // title+exact-duration rule is subsumed by the title key, so
      // one key implements both halves of the spec.
      final key = v.titleKey;
      final cur = best[key];
      if (cur == null) {
        best[key] = (i, v);
        order.add(key);
      } else {
        final a = cur.$2;
        final better =
            sourceRank(v) > sourceRank(a) ||
            (sourceRank(v) == sourceRank(a) && v.score > a.score);
        if (better) best[key] = (cur.$1, v);
      }
    }
    return [for (final k in order) best[k]!.$2];
  }

  bool _add(VideoItem v) {
    if (!isDisplayableResult(v)) return false;
    if (_keys.contains(v.key)) return false;
    // Same video from another source (100% title match, or title +
    // exact duration): the position never changes, but a strictly
    // more playable copy (higher sourceRank) swaps in place — a
    // restricted mirror copy (allpornstream/feettube, rank 0) must
    // never shadow a direct copy that arrives in a later batch.
    if (v.titleKey.isNotEmpty && _titles.contains(v.titleKey)) {
      final i = _items.indexWhere((e) => e.titleKey == v.titleKey);
      if (i >= 0 && sourceRank(v) > sourceRank(_items[i])) {
        _keys.remove(_items[i].key);
        _keys.add(v.key);
        _items[i] = v;
        return true;
      }
      return false;
    }
    if (_items.length >= maxItems) return false;
    _keys.add(v.key);
    if (v.titleKey.isNotEmpty) _titles.add(v.titleKey);
    _items.add(v);
    return true;
  }

  /// Returns true if anything new was appended.
  bool addBatch(List<VideoItem> batch) {
    if (batch.isEmpty) return false;
    // Consensus counts distinct hosts per title+duration across this
    // batch AND what is already displayed, computed before dedupe
    // drops the duplicate copies. Then dedupe, then tier order
    // inside the batch only; appending never reorders shown items.
    final List<VideoItem> sorted;
    if (query.trim().isEmpty) {
      sorted = dedupeBatch(batch)..sort((a, b) => b.score.compareTo(a.score));
    } else {
      final counts = SearchParser.consensusCounts([..._items, ...batch]);
      final rescored = [
        for (final v in batch)
          v.copyWith(
            score: SearchParser.smartScore(
              v,
              query,
              sourcesCount: counts['${v.titleKey}|${v.seconds}'] ?? 1,
            ),
          ),
      ];
      sorted = SearchParser.rankBatch(
        dedupeBatch(rescored),
        query,
        countsOverride: counts,
      );
    }
    var changed = false;
    for (final v in sorted) {
      if (_add(v)) changed = true;
    }
    if (changed) _painted = true;
    return changed;
  }

  bool get painted => _painted;
}

/// allpornstream mirror gate. Search cards carry no provider info,
/// and a doodstream-only post can never play (Cloudflare blocks
/// script clients; we do not bypass it). Every shown video must
/// work, so each allpornstream card is verified against its post
/// page before it may appear: only posts with a mixdrop, streamtape
/// or filemoon mirror pass. Mirrors sit in the first ~140 KB of the
/// RSC payload (measured), so the probe reads a capped prefix.
/// Verdicts are cached per post for the session.
abstract final class ApsMirrorFilter {
  static const _playable = {'mixdrop', 'streamtape', 'filemoon'};
  static final Map<String, bool> _verdicts = {};

  static bool isAps(VideoItem v) =>
      (Uri.tryParse(v.url)?.host.toLowerCase() ?? '').contains('allpornstream');

  /// Providers named in a post page body (testable).
  static Set<String> providersOf(String body) {
    final flat = body
        .replaceAll(r'\\"', '"')
        .replaceAll(r'\"', '"')
        .replaceAll(r'\/', '/');
    return {
      for (final m in RegExp(
        r'"hosting_provider"\s*:\s*"([^"]+)"',
      ).allMatches(flat))
        m.group(1)!.toLowerCase(),
    };
  }

  /// True only with a playable mirror; doodstream-only (or no
  /// mirror info at all) is not playable.
  static bool playableBody(String body) =>
      providersOf(body).any(_playable.contains);

  static Future<bool> _verify(VideoItem v) async {
    final cached = _verdicts[v.url];
    if (cached != null) return cached;
    final r = await get(
      v.url,
      referer: v.url,
      timeout: const Duration(seconds: 8),
      maxBytes: 160 * 1024,
    );
    // Unverified = not shown: a card that might be doodstream-only
    // must never surface and fail on tap.
    final ok = r != null && playableBody(r.body);
    _verdicts[v.url] = ok;
    return ok;
  }

  /// Drop doodstream-only allpornstream items; other sources pass
  /// through untouched. Probes run concurrently (network gate caps
  /// sockets) while other sources keep streaming.
  static Future<List<VideoItem>> filter(List<VideoItem> items) async {
    if (!items.any(isAps)) return items;
    // Bounded 4-wide: unbounded verifies grabbed the shared page
    // gate (10) and starved every other source's search.
    final verdicts = List<bool>.filled(items.length, true);
    var next = 0;
    Future<void> worker() async {
      while (next < items.length) {
        final i = next++;
        if (isAps(items[i])) verdicts[i] = await _verify(items[i]);
      }
    }

    await Future.wait([for (var w = 0; w < 4; w++) worker()]);
    return [
      for (var i = 0; i < items.length; i++)
        if (verdicts[i]) items[i],
    ];
  }
}

/// Aggregated search.
///
/// - All sources run concurrently (network gate caps sockets), results
///   stream in as each source finishes, throttled so the UI rebuilds only
///   a few times a second.
/// - Results are cached in memory (LRU, 10 queries) and on disk (last 24
///   searches, stale-while-revalidate) so Home opens instantly.
/// - One generation counter per channel (Home, Search tab), so one
///   screen's new query never cancels the other screen's load.
class Search {
  static final Search instance = Search._();
  Search._();
  static const ttl = Duration(minutes: 15);
  static const _memEntries = 10;

  final List<SourceDef> sources = buildSources();
  final LinkedHashMap<String, _Entry> _mem = LinkedHashMap();
  // Per-source cumulative identities (GPT merge): page N rejects results
  // already returned by any earlier page from that source.
  final LinkedHashMap<String, List<VideoItem>> _sourcePageCumulative =
      LinkedHashMap();
  final Map<String, int> _gens = {};
  bool _stale(String ch, int gen) => _gens[ch] != gen;

  String _sourcePageKey(String query, String host, int page) =>
      '${query.trim().toLowerCase()}|$host|$page';

  void _rememberSourcePage(String key, List<VideoItem> cumulative) {
    _sourcePageCumulative.remove(key);
    _sourcePageCumulative[key] = List.unmodifiable(cumulative);
    while (_sourcePageCumulative.length > 450) {
      _sourcePageCumulative.remove(_sourcePageCumulative.keys.first);
    }
  }

  Future<List<VideoItem>> _fetch(
    SourceDef s,
    String query,
    String ch,
    int gen, {
    int page = 1,
  }) async {
    for (final url in s.pageUrlsFor(query, page)) {
      if (_stale(ch, gen)) return const [];
      final r = await get(
        url,
        referer: url,
        timeout: Duration(seconds: s.primary ? 8 : 5),
        cancelled: () => _stale(ch, gen),
        desktopUa: s.desktopUa,
      );
      if (r == null || _stale(ch, gen)) continue;
      List<VideoItem> items;
      try {
        items = await _parseAsync(r.body, url, query);
      } catch (e) {
        Diag.note('search.parse', e, status: r.statusCode);
        continue;
      }
      if (items.isNotEmpty) {
        // allpornstream: hide doodstream-only posts before display.
        if (s.host.contains('allpornstream')) {
          items = await ApsMirrorFilter.filter(items);
          if (_stale(ch, gen)) return const [];
        }
        final pageKey = _sourcePageKey(query, s.host, page);
        if (page > 1) {
          final previous =
              _sourcePageCumulative[_sourcePageKey(query, s.host, page - 1)];
          if (previous != null && previous.isNotEmpty) {
            final novel = SearchParser.onlyNewPageItems(previous, items);
            if (novel.isEmpty) {
              Diag.note(
                'search.paginationDuplicate.${s.host}',
                StateError('page returned no new items'),
              );
              return const [];
            }
            _rememberSourcePage(pageKey, [...previous, ...novel]);
            return novel;
          }
        }
        _rememberSourcePage(pageKey, items);
        return items;
      }
      if (s.primary) break;
    }
    return const [];
  }

  void _remember(String key, List<VideoItem> items) {
    _mem.remove(key);
    _mem[key] = _Entry(items, DateTime.now());
    while (_mem.length > _memEntries) {
      _mem.remove(_mem.keys.first);
    }
  }

  /// [onHasNext] receives per-source pagination truth once every
  /// source answered: true only if at least one source that HAS a
  /// verified page template returned results on this page. The UI
  /// must not infer a next page from an aggregate result count.
  Stream<List<VideoItem>> stream(
    String query, {
    String channel = 'search',
    int page = 1,
    void Function(bool hasNext)? onHasNext,
  }) async* {
    final gen = _gens[channel] = (_gens[channel] ?? 0) + 1;
    final key = '${query.trim().toLowerCase()}#$page';

    // 1) Memory, then disk. Fresh -> done. Stale -> show it, then refresh.
    var shown = false;
    var cached = _mem[key];
    if (cached != null) {
      _mem.remove(key);
      _mem[key] = cached; // mark as recently used
    } else {
      final d = await DiskCache.read(key);
      if (_stale(channel, gen)) return;
      if (d != null) {
        cached = _Entry(d.items, d.at);
        _remember(key, d.items);
        _mem[key] = cached;
      }
    }
    // Never yield the raw cache: filter + sort it first (prepareSeed),
    // so a polluted cache cannot freeze unrelated titles on top. If
    // filtering empties it, there is no cache paint (skeleton, then
    // network) and the refreshed result overwrites the bad entry.
    var seed = const <VideoItem>[];
    if (cached != null) {
      seed = SearchParser.prepareSeed(cached.items, query);
      // Cached allpornstream cards predate the mirror gate: verify
      // them too, so a doodstream-only copy never paints from cache.
      if (seed.any(ApsMirrorFilter.isAps)) {
        seed = await ApsMirrorFilter.filter(seed);
        if (_stale(channel, gen)) return;
      }
      if (seed.isNotEmpty) {
        yield seed;
        shown = true;
      }
      // No fresh-cache shortcut: every search queries ALL 45 verified
      // sources, cache only paints instantly while they run.
    }

    // 2) Network: every source at once, gate-limited, progressive.
    // Displayed order is frozen from first paint: seed items keep their
    // places and late arrivals append below only (see StableResults).
    final stable = StableResults(seed, query);
    var queried = 0;
    final clock = Stopwatch()..start();
    var lastYield = -1000;
    final pending = <VideoItem>[];
    var anySourceHasNext = false;
    await for (final (source, list) in Stream.fromFutures(
      sources.map((s) async {
        queried++;
        return (s, await _fetch(s, query, channel, gen, page: page));
      }),
    )) {
      if (_stale(channel, gen)) return;
      if (source.pageTemplate != null && list.isNotEmpty) {
        anySourceHasNext = true;
      }
      pending.addAll(list);
      final now = clock.elapsedMilliseconds;
      if (pending.isNotEmpty && now - lastYield >= 300) {
        lastYield = now;
        final batch = [...pending];
        pending.clear();
        if (stable.addBatch(batch)) {
          shown = true;
          yield stable.items;
        }
      }
      // No early exit: remaining sources still finish so every site
      // was truly searched; StableResults caps display at 240.
    }
    assert(page > 1 || queried == sources.length);
    if (_stale(channel, gen)) return;
    onHasNext?.call(anySourceHasNext);
    stable.addBatch(pending);
    final fin = stable.items;
    if (fin.isNotEmpty) {
      _remember(key, fin);
      unawaited(DiskCache.write(key, fin));
      yield fin;
    } else if (!shown) {
      yield const [];
    }
  }

  Future<void> clearCache() async {
    _mem.clear();
    await DiskCache.clear();
  }
}
