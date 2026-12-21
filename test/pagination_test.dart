import 'package:flutter_test/flutter_test.dart';
import 'package:noir/sources.dart';

void main() {
  test('43 sources have verified page template, 3 page-1 only', () {
    final withPage = kSources.where((s) => s.pageTemplate != null).length;
    expect(kSources.length, 46);
    expect(withPage, 43);
  });

  test('page 1 urls unchanged, page 2 uses verified template', () {
    for (final s in kSources) {
      expect(s.pageUrlsFor('feet', 1), s.urlsFor('feet'));
      final p2 = s.pageUrlsFor('feet', 2);
      if (s.pageTemplate == null) {
        expect(p2, isEmpty, reason: s.host);
      } else {
        expect(p2.single, contains('2'), reason: s.host);
        expect(p2.single, isNot(contains('{page}')), reason: s.host);
      }
    }
  });

  test('KVS ajax and path patterns', () {
    final byHost = {for (final s in kSources) s.host: s};
    expect(
      byHost['findhername.net']!.pageUrlsFor('feet', 3).single,
      contains('from_videos=3'),
    );
    expect(
      byHost['www.porngo.com']!.pageUrlsFor('feet', 3).single,
      'https://www.porngo.com/search/feet/3/',
    );
    expect(
      byHost['www.youjizz.com']!.pageUrlsFor('feet', 3).single,
      'https://www.youjizz.com/search/feet-3.html',
    );
    expect(byHost['x-tg.tube']!.pageUrlsFor('feet', 2).single,
        'https://x-tg.tube/search/feet/2/');
    expect(byHost['x-x-x.tube']!.pageUrlsFor('feet', 2).single,
        'https://x-x-x.tube/search/feet/2/');
  });
}
