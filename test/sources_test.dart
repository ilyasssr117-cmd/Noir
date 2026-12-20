import 'package:flutter_test/flutter_test.dart';
import 'package:noir/sources.dart';

void main() {
  test('45 sources, 8 solved restored, 5 added, 5 removed stay out', () {
    expect(kSources.length, 45);
    final hosts = kSources.map((s) => s.host).toSet();
    for (final h in [
      'www.eporner.com',
      'fullporner.com',
      'thotchicks.com',
      'www.youjizz.com',
      'hornyleak.tv',
      'influencersgonewild.com',
      'leakporner.com',
      'leakslove.com',
    ]) {
      expect(hosts, contains(h), reason: h);
    }
    for (final h in [
      'www.pornhub.com',
      'x-video.com',
      'www.xvideos.com',
      'xx-videos.com',
      'thothub.to',
    ]) {
      expect(hosts, isNot(contains(h)), reason: h);
    }
    for (final h in [
      'pornone.com',
      'www.fpo.xxx',
      'www.thepornbang.com',
      'allpornstream.com',
      'feettube.net',
    ]) {
      expect(hosts, contains(h), reason: h);
    }
    final pn = kSources.singleWhere((s) => s.host == 'pornone.com');
    expect(pn.desktopUa, isTrue);
    expect(
      pn.pageUrlsFor('feet', 2).single,
      'https://pornone.com/search/2?q=feet',
    );
    final ft = kSources.singleWhere((s) => s.host == 'feettube.net');
    expect(ft.urlsFor('footjob').single, 'https://feettube.net/tag/footjob/');
    final igw = kSources.singleWhere(
      (s) => s.host == 'influencersgonewild.com',
    );
    expect(
      igw.urlsFor('test').single,
      'https://influencersgonewild.com/?s=test',
    );
    final lp = kSources.singleWhere((s) => s.host == 'leakporner.com');
    expect(lp.urlsFor('test').single, 'https://tv.leakporner.com/?s=test');
  });
}
