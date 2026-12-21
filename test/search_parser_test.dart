import 'package:flutter_test/flutter_test.dart';
import 'package:noir/search.dart';
import 'package:noir/sources.dart';

String _card(String title, String slug) =>
    '''
<div class="card">
  <a href="/video/$slug" title="$title">
    <img src="https://cdn.example.com/$slug.jpg" alt="$title">
    <span>12:34</span>
  </a>
</div>''';

String _page(List<String> cards, {String banner = ''}) =>
    '<html><body>$banner${cards.join()}</body></html>';

void main() {
  final random = [
    _card('Popular video one', 'popular-one'),
    _card('Trending clip two', 'trending-two'),
    _card('Random upload three', 'random-three'),
  ];

  test('gibberish zero only via no-result marker / fallback hosts', () {
    // Generic host, no marker: site search is trusted (smart search).
    expect(
      SearchParser.parse(
        _page(random),
        'https://example.com/search/xqzvkwjplm',
        'xqzvkwjplm',
      ).length,
      3,
    );
    // Evidenced random-fallback hosts (live 2026-12-21): gibberish
    // page with nothing title-relevant returns zero.
    for (final host in ['sheeshfans.com', 'www.thepornbang.com']) {
      expect(
        SearchParser.parse(
          _page(random),
          'https://$host/search/?q=zzxqwvkj',
          'zzxqwvkj',
        ),
        isEmpty,
        reason: host,
      );
    }
    // hornyfap/shareanynudes: 'Top Videos Today' heading, no
    // 'Videos for:' heading = gibberish fallback: zero.
    expect(
      SearchParser.parse(
        _page(random, banner: '<h2>Top Videos Today</h2>'),
        'https://hornyfap.tv/search/?q=zzxqwvkj',
        'zzxqwvkj',
      ),
      isEmpty,
    );
    // KVS empty-list marker above a random Top fallback: zero.
    expect(
      SearchParser.parse(
        _page(random, banner: '<p>There is no data in this list.</p>'),
        'https://leak.xxx/search/?q=zzxqwvkj',
        'zzxqwvkj',
      ),
      isEmpty,
    );
  });

  test('arab mistress on x-fetish: content matches, titles kept', () {
    // User example 2026-12-21: VXTUBE shows these, NOIR dropped the
    // whole page because no title contains both query words.
    final items = SearchParser.parse(
      _page([
        _card('Mistress Sophia Sahara - Part 3', 'mistress-sophia-3'),
        _card('Mistress Sophia Sahara - Part 2', 'mistress-sophia-2'),
        _card('Young Goddess Club - Arabian Goddess', 'ygc-arabian'),
        _card('Young Goddess Club - Goddess Domination', 'ygc-dom'),
        _card('Mistress Cleopatra aka Mistresscleo', 'mistress-cleo'),
      ]),
      'https://x-fetish.tube/search/arab-mistress/',
      'arab mistress',
    );
    expect(items.length, 5);
  });

  test('no-result page with recommended cards returns zero', () {
    for (final banner in [
      '<p>No results for “xqzvkwjplm”</p>',
      '<p>No videos for “xqzvkwjplm” yet – here are popular videos instead.</p>',
      '<p>No video match with this search.</p>',
      '<p>Sorry, no results were found.</p>',
    ]) {
      final items = SearchParser.parse(
        _page(random, banner: banner),
        'https://example.com/search/?q=xqzvkwjplm',
        'xqzvkwjplm',
      );
      expect(items, isEmpty, reason: banner);
    }
  });

  test('smart search: trust site results, title mismatch kept', () {
    final items = SearchParser.parse(
      _page([
        _card('Beautiful feet worship', 'beautiful-feet-worship'),
        _card('Foot massage session', 'foot-massage-session'),
        _card('Cooking pasta at home', 'cooking-pasta'),
      ]),
      'https://example.com/search/feet',
      'feet',
    );
    // Site search is trusted: content may match even when the title
    // does not, so the pasta-titled card stays (score sorts it last
    // in merged results). Only no-result/random pages are excluded.
    expect(items.map((v) => v.title), [
      'Beautiful feet worship',
      'Foot massage session',
      'Cooking pasta at home',
    ]);
  });

  test('smart search: two-word query trusts site, exact matches exist', () {
    final items = SearchParser.parse(
      _page([
        _card('Diva with a luxurious body', 'diva-luxurious-body'),
        _card('Nisrin interview session', 'nisrin-interview'),
        _card('Nisrin meets the diva', 'nisrin-meets-diva'),
        _card('Diva Nisrin special', 'diva-nisrin-special'),
      ]),
      'https://example.com/search/diva-nisrin',
      'diva nisrin',
    );
    expect(items.length, 4);
  });

  test('smart search: synonym relevance still anchors trust', () {
    final items = SearchParser.parse(
      _page([
        _card('Foot worship session', 'foot-worship-session'),
        _card('Feet massage only', 'feet-massage-only'),
      ]),
      'https://example.com/search/feet-worship',
      'feet worship',
    );
    expect(items.length, 2);
  });

  test('non-Latin query matches literally when present', () {
    final items = SearchParser.parse(
      _page([
        _card('فيديو حجتكهرىختتكحك كامل', 'arabic-one'),
        _card('Popular video one', 'popular-one'),
      ]),
      'https://example.com/search/',
      'حجتكهرىختتكحك',
    );
    // Site page trusted as-is.
    expect(items.length, 2);
  });

  test('slug never empty for non-Latin query', () {
    const s = SourceDef('x', ['https://x/search/{slug}/']);
    final url = s.urlsFor('حجتكهرىختتكحك').single;
    expect(url, isNot('https://x/search//'));
    expect(url, contains('%D8%AD'));
    expect(s.urlsFor('feet worship').single, 'https://x/search/feet-worship/');
  });
}
