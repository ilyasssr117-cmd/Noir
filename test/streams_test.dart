import 'package:flutter_test/flutter_test.dart';
import 'package:noir/net.dart';
import 'package:noir/streams.dart';

void main() {
  formatTests();
  group('extraction', () {
    test('escaped-slash JSON urls are found', () {
      const html =
          r'''{"file":"https:\/\/cdn.example.com\/v\/abc.mp4?x=1\u0026y=2"}''';
      final c = Streams.extract(html, 'https://example.com/watch/1');
      expect(c, isNotEmpty);
      expect(c.first.url, contains('cdn.example.com/v/abc.mp4'));
    });

    test('mediaDefinitions videoUrl ranks trusted, poster rejected', () {
      const html = '''
      <script>var mediaDefinitions=[
        {"quality":"720","videoUrl":"https://cdn.example.com/v/720.mp4"},
        {"quality":"poster","videoUrl":"https://cdn.example.com/poster.mp4"}
      ];</script>''';
      final c = Streams.extract(html, 'https://example.com/watch/1');
      expect(c.length, 1);
      expect(c.first.rank, 1);
      expect(c.first.label, '720p');
    });

    test('ad and preview candidates rejected, real kept', () {
      const html = '''
      <script>
      var a="https://ads.example.com/preroll.mp4";
      var b="https://cdn.example.com/preview_123.mp4";
      video_alt_url = 'https://cdn.example.com/real_720.mp4';
      </script>''';
      final c = Streams.extract(html, 'https://example.com/watch/1');
      expect(c.length, 1);
      expect(c.first.url, contains('real_720'));
      expect(c.first.rank, 0);
    });

    test('download=true variant normalized to plain stream', () {
      const html =
          """video_alt_url = 'https://cdn.example.com/get_file/1/abc.mp4/?download=true&download_filename=x.mp4';""";
      final c = Streams.extract(html, 'https://example.com/watch/1');
      expect(c.single.url, isNot(contains('download=true')));
    });

    test('quality group: same video qualities share group', () {
      const html = '''
      <script>
      video_alt_url = 'https://cdn.example.com/v/abc_720.mp4';
      var x="https://cdn.example.com/v/abc_360.mp4";
      var y="https://cdn.example.com/v/other_720.mp4";
      </script>''';
      final c = Streams.extract(html, 'https://example.com/watch/1');
      final abc = c.where((e) => e.url.contains('abc')).toList();
      expect(abc.length, 2);
      expect(abc[0].group, abc[1].group);
    });
  });

  group('request duplication', () {
    test('eporner derived hash matches captured XHR hash', () {
      expect(
        Streams.epornerDerivedHash('a3819e224d15c6fb3227c0b9c4f846b9'),
        '19d7vvmldzbp7dwzjcp1inh5tl',
      );
    });

    test('CryptoJS AES decrypt (thotplay videoURL)', () {
      // openssl enc -aes-256-cbc -pass pass:0123...cdef -md md5
      const payload =
          'U2FsdGVkX18kqRFXDpzq4vX0gYpP2eE4ETXgeqtNIB8DiQJp8fCABw0AHPhdhWZZYxzB4K11wp3CrXh41pc1Kfz5UOYVa2kyMZLKhKHzf9s=';
      expect(
        Streams.cryptoJsDecrypt(payload, '0123456789abcdef0123456789abcdef'),
        'https://thotplay.com/api-embed/abc/index.m3u8?token=x',
      );
      expect(Streams.cryptoJsDecrypt(payload, 'wrong'), isNull);
    });

    test('Dean Edwards unpack (leakslove packed config)', () {
      const html =
          "eval(function(p,a,c,k,e,d){}('0 1 2',10,3,'jwplayer|setup|file'.split('|')))";
      expect(Streams.unpackDeanEdwards(html), 'jwplayer setup file');
    });

    test('repeated probe of same URL is one network request', () async {
      NetStats.reset();
      // Unroutable host: probe fails fast-ish, but must be cached and
      // deduped so 10 calls = 1 counted probe.
      const url = 'https://nonexistent.invalid/v.mp4';
      final results = await Future.wait([
        for (var i = 0; i < 10; i++) probe(url, 'https://example.com/'),
      ]);
      expect(results.every((r) => !r.ok), isTrue);
      expect(NetStats.probes, 1);
      await probe(url, 'https://example.com/');
      expect(NetStats.probes, 1, reason: 'cached probe must not re-request');
    });
  });
}

void formatTests() {
  group('player headers (zload/watchporn)', () {
    test('referer-host session cookies reach cross-host stream', () {
      storeCookiesForTest(
        'https://watchporn.to/video/123/',
        '__ddg1_=a; Path=/, PHPSESSID=b; Path=/, kt_acctoken=c; Path=/',
      );
      final h = headers(
        'https://watchporn.to/video/123/',
        forUrl:
            'https://srv47.zload.cc/remote_control.php?file=x_720.mp4',
        sessionCookies: true,
      );
      expect(h['Referer'], 'https://watchporn.to/video/123/');
      expect(h['Cookie'], contains('__ddg1_=a'));
      expect(h['Cookie'], contains('PHPSESSID=b'));
      expect(h['Cookie'], contains('kt_acctoken=c'));
      expect(h['User-Agent'], contains('iPhone'));
    });
  });

  group('format detection (stuck loading)', () {
    test('progressive mp4 behind .php endpoint via magic bytes', () {
      final head = [0, 0, 0, 24, ...'ftyp'.codeUnits, ...'isom'.codeUnits];
      expect(
        detectStreamFormat(
          'https://srv47.zload.cc/remote_control.php?file=abc',
          contentType: 'application/octet-stream',
          head: head,
        ),
        StreamFormat.progressive,
      );
    });

    test('php endpoint with video/mp4 content-type', () {
      expect(
        detectStreamFormat('https://x.example/get_file.php?id=1',
            contentType: 'video/mp4'),
        StreamFormat.progressive,
      );
    });

    test('extension-less HLS via content-type and playlist head', () {
      expect(
        detectStreamFormat('https://x.example/list/enc1',
            contentType: 'application/vnd.apple.mpegurl'),
        StreamFormat.hls,
      );
      expect(
        detectStreamFormat('https://x.example/list/enc1',
            head: '#EXTM3U\n#EXT-X-VERSION:3'.codeUnits),
        StreamFormat.hls,
      );
    });

    test('disguised segment alone unknown; extensions as last hint', () {
      expect(detectStreamFormat('https://x.example/seg.txt'),
          StreamFormat.unknown);
      expect(detectStreamFormat('https://x.example/seg.woff2'),
          StreamFormat.unknown);
      expect(detectStreamFormat('https://x.example/v_720.mp4?t=1'),
          StreamFormat.progressive);
      expect(detectStreamFormat('https://x.example/master.m3u8'),
          StreamFormat.hls);
    });

    test('generic extract flags m3u8 hls and mp4 progressive', () {
      const html = "<script>"
          "video_alt_url = 'https://cdn.example.com/v/abc_720.mp4';"
          'var h = "https://cdn.example.com/v/abc/master.m3u8";'
          '</script>';
      final c = Streams.extract(html, 'https://example.com/watch/1');
      expect(c.firstWhere((e) => e.url.endsWith('.mp4')).progressive, isTrue);
      expect(c.firstWhere((e) => e.url.endsWith('.m3u8')).hls, isTrue);
    });
  });
}
