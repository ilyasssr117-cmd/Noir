import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noir/net.dart';
import 'package:noir/search.dart';
import 'package:noir/streams.dart';

void main() {
  group('fix7 search parser (pornone/thepornbang)', () {
    test('svg icon before real thumb does not drop the card', () {
      const page = '''
<html><body>
<a class="videocard" href="/fetish/erotic-feet/1/">
  <img src="/icons/hd.svg" alt="HD Video">
  <img src="/icons/addto.svg" alt="Add to">
  <img class="thumbimg" data-src="https://th.example.com/t/1/b155.jpg"
       alt="Erotic feet hardcore">
  <span>28:49</span>
</a>
<a class="thumb" href="/video/jenna-feet_v3/">
  <img src="/theme/bang/images/f3.svg" alt="activity indicator">
  <img class="lazy-load thumb-img" src="data:image/png;base64,AAAA"
       data-original="/images/thumb/42.webp" alt="Jenna feet attention">
  <span>33:23</span>
</a>
</body></html>''';
      final items = SearchParser.parse(
        page,
        'https://pornone.com/search?q=feet',
        'feet',
      );
      expect(items, hasLength(2));
      expect(items.first.thumb, 'https://th.example.com/t/1/b155.jpg');
      expect(items.first.title, isNot(contains('HD Video')));
      expect(
        items.last.thumb,
        'https://pornone.com/images/thumb/42.webp',
      );
    });
  });

  group('fix7 extraction (thotslife/xxbrits/porntn)', () {
    test('image contentUrl is never a stream candidate', () {
      const html = '''
<script type="application/ld+json">
{"contentUrl":"https://cdn.example.com/poster.jpg"}</script>
<video src="https://cdn4.example.com/movie.mp4"></video>''';
      final c = Streams.extract(html, 'https://thotslife.com/post/1');
      expect(c.map((e) => e.url), ['https://cdn4.example.com/movie.mp4']);
    });

    test('profiles: xxbrits kvs, porntn doorway, leakporner kauEmbed', () {
      expect(profileForHost('www.xxbrits.com'), 'kvs');
      expect(profileForHost('porntn.com'), 'porntnDoorway');
      expect(profileForHost('tv.leakporner.com'), 'kauEmbed');
      expect(kDedicatedProfiles, contains('porntnDoorway'));
      expect(kDedicatedProfiles, contains('kauEmbed'));
    });
  });

  group('fix7 probe magic (gif placeholder)', () {
    late HttpServer server;
    late String base;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = 'http://127.0.0.1:${server.port}';
      server.listen((req) {
        final res = req.response;
        if (req.uri.path == '/placeholder.mp4') {
          res.headers.contentType = ContentType('image', 'gif');
          res.add('GIF89a'.codeUnits.followedBy(List.filled(600, 0)).toList());
        } else if (req.uri.path == '/segment.html') {
          res.headers.contentType = ContentType('text', 'html');
          final ts = List<int>.filled(564, 0);
          ts[0] = 0x47;
          ts[188] = 0x47;
          ts[376] = 0x47;
          res.add(ts);
        } else {
          res.statusCode = 404;
        }
        res.close();
      });
    });

    tearDown(() => server.close(force: true));

    test('GIF placeholder probes not-ok', () async {
      final p = await probe('$base/placeholder.mp4', base);
      expect(p.ok, isFalse);
    });

    test('disguised TS segment probes ok', () async {
      final p = await probe('$base/segment.html', base);
      expect(p.ok, isTrue);
    });
  });
}
