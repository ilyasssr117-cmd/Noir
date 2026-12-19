import 'package:flutter_test/flutter_test.dart';
import 'package:noir/sources.dart';

void main() {
  test('40 sources, 8 solved restored, 5 removed stay out', () {
    expect(kSources.length, 40);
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
    final igw =
        kSources.singleWhere((s) => s.host == 'influencersgonewild.com');
    expect(
        igw.urlsFor('test').single, 'https://influencersgonewild.com/?s=test');
    final lp = kSources.singleWhere((s) => s.host == 'leakporner.com');
    expect(lp.urlsFor('test').single, 'https://tv.leakporner.com/?s=test');
  });
}
