import 'package:flutter_test/flutter_test.dart';
import 'package:noir/search.dart';
import 'package:noir/sources.dart';

String _card(String title, String slug) => '''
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

  test('Arabic gibberish returns zero, not random/popular cards', () {
    final items = SearchParser.parse(
      _page(random),
      'https://example.com/search/',
      'حجتكهرىختتكحك',
    );
    expect(items, isEmpty);
  });

  test('Latin gibberish returns zero', () {
    final items = SearchParser.parse(
      _page(random),
      'https://example.com/search/xqzvkwjplm',
      'xqzvkwjplm',
    );
    expect(items, isEmpty);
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

  test('normal query still returns relevant, drops unrelated', () {
    final items = SearchParser.parse(
      _page([
        _card('Beautiful feet worship', 'beautiful-feet-worship'),
        _card('Foot massage session', 'foot-massage-session'),
        _card('Cooking pasta at home', 'cooking-pasta'),
      ]),
      'https://example.com/search/feet',
      'feet',
    );
    // 'feet' matches literally and via the foot synonym; pasta is dropped.
    expect(items.map((v) => v.title), [
      'Beautiful feet worship',
      'Foot massage session',
    ]);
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
    expect(items.length, 1);
    expect(items.single.url, contains('arabic-one'));
  });

  test('slug never empty for non-Latin query', () {
    const s = SourceDef('x', ['https://x/search/{slug}/']);
    final url = s.urlsFor('حجتكهرىختتكحك').single;
    expect(url, isNot('https://x/search//'));
    expect(url, contains('%D8%AD'));
    expect(s.urlsFor('feet worship').single, 'https://x/search/feet-worship/');
  });
}
