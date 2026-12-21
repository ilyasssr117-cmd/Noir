import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noir/download.dart';
import 'package:noir/models.dart';
import 'package:noir/net.dart';
import 'package:noir/player_controls.dart';
import 'package:noir/search.dart';
import 'package:noir/sources.dart';
import 'package:noir/streams.dart';

VideoItem _item(String title, int seconds) => VideoItem(
  title: title,
  url: 'https://example.com/${title.hashCode}',
  thumb: 'https://example.com/t.jpg',
  seconds: seconds,
);

void main() {
  group('cookie scope (MAJOR-01)', () {
    setUp(clearCookiesForTest);

    test('host-only cookie never reaches parent or sibling', () {
      storeCookiesForTest('https://sub.example.com/a', 'sid=1; Path=/');
      expect(cookieHeaderFor('https://sub.example.com/b'), contains('sid=1'));
      expect(cookieHeaderFor('https://example.com/'), isNull);
      expect(cookieHeaderFor('https://other.example.com/'), isNull);
    });

    test('Domain attribute widens to subdomains, foreign Domain rejected', () {
      storeCookiesForTest(
        'https://sub.example.com/',
        'a=1; Domain=example.com; Path=/',
      );
      storeCookiesForTest(
        'https://sub.example.com/',
        'b=2; Domain=evil.com; Path=/',
      );
      expect(cookieHeaderFor('https://example.com/'), contains('a=1'));
      expect(cookieHeaderFor('https://www.example.com/'), contains('a=1'));
      expect(cookieHeaderFor('https://evil.com/'), isNull);
    });

    test('Secure, Path and expiry are enforced', () {
      storeCookiesForTest(
        'https://example.com/app/page',
        's=1; Secure; Path=/app',
      );
      storeCookiesForTest(
        'https://example.com/',
        'old=1; Max-Age=0; Path=/',
      );
      expect(cookieHeaderFor('http://example.com/app/x'), isNull);
      expect(cookieHeaderFor('https://example.com/other'), isNull);
      expect(
        cookieHeaderFor('https://example.com/app/x'),
        contains('s=1'),
      );
      expect(cookieHeaderFor('https://example.com/app/x'), isNot(contains('old')));
    });

    test('referer cookies merge only with explicit session opt-in', () {
      storeCookiesForTest('https://watch.example/video/1', 'sid=9; Path=/');
      final plain = headers(
        'https://watch.example/video/1',
        forUrl: 'https://cdn.example/v.mp4',
      );
      expect(plain['Cookie'], isNull);
      final session = headers(
        'https://watch.example/video/1',
        forUrl: 'https://cdn.example/v.mp4',
        sessionCookies: true,
      );
      expect(session['Cookie'], contains('sid=9'));
    });
  });

  group('whole-word relevance (MAJOR-04)', () {
    test('partial word does not match, short words are required', () {
      expect(
        SearchParser.relevant('Party Night', 'https://x/party', 'art'),
        isFalse,
      );
      expect(
        SearchParser.relevant('Feet Scene', 'https://x/feet', 'a feet'),
        isFalse,
        reason: 'short word "a" must not be silently dropped',
      );
      expect(
        SearchParser.relevant('A Feet Scene', 'https://x/a-feet', 'a feet'),
        isTrue,
      );
    });

    test('concatenated brand token still matches at its edge', () {
      expect(
        SearchParser.relevant(
          'LoveHerFeet Scene',
          'https://x/loveherfeet-scene',
          'feet',
        ),
        isTrue,
      );
    });
  });

  group('displayability + unicode dedupe (MAJOR-05, MINOR-02)', () {
    test('duration revalidated: 0/29 rejected, 30 accepted', () {
      expect(isDisplayableResult(_item('A', 0)), isFalse);
      expect(isDisplayableResult(_item('A', 29)), isFalse);
      expect(isDisplayableResult(_item('A', 30)), isTrue);
      final seed = SearchParser.prepareSeed(
        [_item('Feet Short', 10), _item('Feet Long', 600)],
        'feet',
      );
      expect(seed.single.title, 'Feet Long');
    });

    test('Arabic titles get a non-empty dedupe key', () {
      final a = _item('مشهد جميل', 600);
      expect(a.titleKey, isNotEmpty);
      final out = StableResults.dedupeBatch([a, _item('مشهد جميل!', 600)]);
      expect(out.length, 1);
    });
  });

  group('seek pending target (MAJOR-07)', () {
    test('rapid taps advance from requested target, clamped', () {
      final acc = SeekAccumulator();
      final t0 = DateTime(2026);
      Duration tap(bool f, int ms) => acc.next(
        position: const Duration(seconds: 100),
        duration: const Duration(seconds: 130),
        forward: f,
        now: t0.add(Duration(milliseconds: ms)),
      );
      expect(tap(true, 0), const Duration(seconds: 110));
      expect(tap(true, 100), const Duration(seconds: 120));
      expect(tap(true, 200), const Duration(seconds: 130));
      expect(tap(true, 300), const Duration(seconds: 130));
      expect(tap(false, 400), const Duration(seconds: 120));
      // After the window, rebases on the real position.
      expect(tap(true, 5000), const Duration(seconds: 110));
    });
  });

  group('profile dispatch (MAJOR-02)', () {
    test('every one of the 46 sources resolves to a profile', () {
      for (final s in kSources) {
        expect(profileForHost(s.host), isNotNull, reason: s.host);
      }
      expect(profileForHost('enmob.ifuqyou.com'), 'kvs');
      expect(profileForHost('tv.leakporner.com'), 'kauEmbed');
      expect(kDedicatedProfiles, contains('xtremestream'));
    });
  });

  group('diagnostics (MINOR-06)', () {
    test('log carries stage/category only, never URLs or cookies', () {
      Diag.clearForTest();
      Diag.note('streams.dedicated.kvs', StateError('x'), status: 403);
      expect(Diag.log.single, contains('http=403'));
      expect(Diag.log.single, isNot(contains('http://')));
      expect(Diag.log.single, isNot(contains('Cookie')));
    });
  });

  group('download stall (MAJOR-10)', () {
    test('silent server fails resumable instead of hanging', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var requests = 0;
      server.listen((req) async {
        requests++;
        final resp = req.response;
        resp.headers.contentType = ContentType('video', 'mp4');
        if (requests == 1) {
          resp.contentLength = 100000;
          resp.add(List<int>.filled(1000, 7));
          await resp.flush();
          // Then silence: never close, never send more.
        } else {
          final range = req.headers.value('range');
          final start = range == null
              ? 0
              : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
          resp.statusCode = HttpStatus.partialContent;
          resp.headers.set(
            'content-range',
            'bytes $start-99999/100000',
          );
          resp.add(List<int>.filled(100000 - start, 7));
          await resp.close();
        }
      });
      final dir = await Directory.systemTemp.createTemp('noir_audit');
      final engine = DownloadEngine(
        directory: () async => dir,
        resolve: (v, {required fresh}) async =>
            DownloadTarget('http://127.0.0.1:${server.port}/v.mp4'),
        idleTimeout: const Duration(milliseconds: 300),
      );
      final video = _item('Stall Scene', 600);
      await engine.download(video);
      final task = engine.taskFor(video)!;
      expect(task.state, DownloadState.failed);
      expect(task.receivedBytes, 1000, reason: '.part kept for resume');
      await engine.resume(task);
      expect(task.state, DownloadState.done);
      engine.dispose();
      await server.close(force: true);
      await dir.delete(recursive: true);
    });
  });
}
