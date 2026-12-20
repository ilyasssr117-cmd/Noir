import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_test/flutter_test.dart';
import 'package:noir/models.dart';
import 'package:noir/search.dart';
import 'package:noir/streams.dart';

VideoItem item(String title, String host, int seconds, {int score = 0}) =>
    VideoItem(
      title: title,
      url: 'https://$host/video/$title',
      thumb: 'https://example.com/t.jpg',
      seconds: seconds,
      score: score,
    );

void main() {
  group('cross-site dedupe', () {
    test('same title + exact duration keeps unrestricted copy', () {
      final out = StableResults.dedupeBatch([
        item('Same Scene', 'allpornstream.com', 1800),
        item('Same Scene', 'pornone.com', 1800),
        item('Other Scene', 'feettube.net', 900),
      ]);
      expect(out.length, 2);
      expect(out.first.url, contains('pornone.com'));
    });

    test('100% title match dedupes even if durations differ', () {
      final out = StableResults.dedupeBatch([
        item('Exact Title', 'feettube.net', 1800),
        item('exact title!', 'watchporn.to', 1790),
      ]);
      expect(out.length, 1);
      expect(out.single.url, contains('watchporn.to'));
    });

    test('later playable copy swaps in place, position preserved', () {
      final r = StableResults();
      r.addBatch([
        item('Shown First', 'allpornstream.com', 1800),
        item('Second Scene', 'pornone.com', 900),
      ]);
      final changed = r.addBatch([item('Shown First', 'pornone.com', 1800)]);
      expect(changed, isTrue);
      expect(r.items.length, 2);
      expect(r.items.first.url, contains('pornone.com'));
      expect(r.items.last.title, 'Second Scene');
      // A worse copy never swaps back.
      final back = r.addBatch([item('Shown First', 'feettube.net', 1800)]);
      expect(back, isFalse);
      expect(r.items.first.url, contains('pornone.com'));
    });
  });

  group('allpornstream parser', () {
    test('RSC JSON-LD cards parsed, preview ignored', () {
      const body =
          r'\"@type\":\"VideoObject\",'
          r'\"@id\":\"https://allpornstream.com/post/abc/feet-scene\",'
          r'\"name\":\"Feet Scene Full\",'
          r'\"thumbnailUrl\":[\"https://img.example.com/t.jpg\"],'
          r'\"duration\":\"PT44M21S\"'
          '<video src="https://img.apstream.org/preview_video_x.mp4">';
      final out = SearchParser.parse(
        body,
        'https://allpornstream.com/posts?search=feet',
        'feet',
      );
      expect(out.length, 1);
      expect(out.single.title, 'Feet Scene Full');
      expect(out.single.seconds, 44 * 60 + 21);
      expect(out.single.thumb, 'https://img.example.com/t.jpg');
    });

    test('mirrors parsed with provider preference data', () {
      const body =
          r'\"embed_url\":\"https://doodstream.com/e/aaa\",'
          r'\"hosting_provider\":\"doodstream\"'
          r'\"embed_url\":\"https://mixdrp.click/e/bbb\",'
          r'\"hosting_provider\":\"mixdrop\"';
      final mirrors = Streams.apsMirrors(body);
      expect(mirrors['https://mixdrp.click/e/bbb'], 'mixdrop');
      expect(mirrors['https://doodstream.com/e/aaa'], 'doodstream');
    });
  });

  group('allpornstream mirror gate', () {
    test('doodstream-only post is not playable', () {
      const body =
          r'\\\"embed_url\\\":\\\"https://doodstream.com/e/aaa\\\",'
          r'\\\"hosting_provider\\\":\\\"doodstream\\\"';
      expect(ApsMirrorFilter.providersOf(body), {'doodstream'});
      expect(ApsMirrorFilter.playableBody(body), isFalse);
    });

    test('mixdrop or streamtape mirror is playable', () {
      const mix =
          r'\\\"hosting_provider\\\":\\\"doodstream\\\"'
          r'\\\"hosting_provider\\\":\\\"mixdrop\\\"';
      const tape = r'\\\"hosting_provider\\\":\\\"streamtape\\\"';
      expect(ApsMirrorFilter.playableBody(mix), isTrue);
      expect(ApsMirrorFilter.playableBody(tape), isTrue);
      expect(ApsMirrorFilter.playableBody('no mirrors here'), isFalse);
    });
  });

  group('streamtape botlink', () {
    test('JS substring assembly evaluated, decoys ignored', () {
      const html =
          '<div id="botlink">decoy</div><script>'
          "document.getElementById('botlink').innerHTML = "
          "'//streamtape.com/get_video?id=b2' + "
          "('xyzaOx123&expires=9&ip=1.2.3.4&token=abc').substring(4);"
          '</script>';
      final u = Streams.streamtapeUrl(html);
      expect(u, contains('get_video?id=b2Ox123'));
      expect(u, contains('stream=1'));
    });
  });

  group('feettube crypto', () {
    test('manifest XOR decrypt round-trips', () {
      final vid = 'a' * 32;
      const token = 'tok123';
      final mask = crypto.sha256.convert(utf8.encode('M|$vid|$token')).bytes;
      final plain = utf8.encode('{"720":{"n":3,"durs":[1,2,3]},"cdn":[]}');
      final encrypted = [
        for (var i = 0; i < plain.length; i++) plain[i] ^ mask[i % 32],
      ];
      final j = Streams.feetManifest(encrypted, vid, token);
      expect((j!['720'] as Map)['n'], 3);
    });

    test('AES segment decrypt with index IV', () {
      final key = List<int>.generate(16, (i) => i);
      final iv = List<int>.filled(16, 0)..[15] = 5;
      final aes = enc.Encrypter(
        enc.AES(
          enc.Key.fromUtf8(String.fromCharCodes(key)),
          mode: enc.AESMode.cbc,
        ),
      );
      final ct = aes.encryptBytes(
        utf8.encode('segment-bytes-here!!'),
        iv: enc.IV.fromUtf8(String.fromCharCodes(iv)),
      );
      final pt = Streams.feetSegment(ct.bytes, key, 5);
      expect(utf8.decode(pt), 'segment-bytes-here!!');
    });
  });
}
