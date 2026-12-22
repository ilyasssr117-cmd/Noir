import 'package:flutter_test/flutter_test.dart';
import 'package:noir/models.dart';
import 'package:noir/search.dart';

VideoItem v(
  String title, {
  String url = 'https://example.com/video/x',
  String channel = '',
  String tags = '',
  int seconds = 600,
}) => VideoItem(
  title: title,
  url: url,
  thumb: 'https://example.com/t.jpg',
  seconds: seconds,
  channel: channel,
  tags: tags,
);

void main() {
  test('channel match confirms even when title lacks the name', () {
    final item = v('Sensual practice', channel: 'mewslut');
    final score = SearchParser.smartScore(item, 'mewslut');
    // 40 channel + 7 trust (default host 0.7)
    expect(score, 47);
    expect(SearchParser.tierOf(score), 1);
    final withUrl = v(
      'Sensual practice',
      url: 'https://example.com/mewslut/video',
      channel: 'mewslut',
    );
    expect(SearchParser.smartScore(withUrl, 'mewslut'), 77);
    expect(SearchParser.tierOf(77), 0);
  });

  test('name conflict: Mia Steele sinks for Valerica Steele', () {
    final intruder = v('Mia Steele special');
    final real = v('Valerica Steele special');
    // intruder: signal (steele) so no -25; -35 conflict + 7 trust
    expect(SearchParser.smartScore(intruder, 'valerica steele'), -28);
    // real: 20 title + 7 trust
    expect(SearchParser.smartScore(real, 'valerica steele'), 27);
    final ranked = SearchParser.rankBatch([intruder, real], 'valerica steele');
    expect(ranked.map((e) => e.title).toList(), [
      'Valerica Steele special',
      'Mia Steele special',
    ]);
    // Nothing deleted: intruder is tail, not dropped.
    expect(ranked.length, 2);
  });

  test('conflict excused by channel match', () {
    final item = v('Mia Steele special', channel: 'Valerica Steele');
    // 40 channel + 7 trust, no -35
    expect(SearchParser.smartScore(item, 'valerica steele'), 47);
  });

  test('no signal at all goes to tail, still kept', () {
    final item = v('Reagan Foxx makes a deal');
    expect(SearchParser.smartScore(item, 'mewslut'), -18);
    expect(SearchParser.tierOf(-18), 2);
  });

  test('normalization: mew-slut / mew_slut / mew slut are one name', () {
    final item = v(
      'Virtual classes',
      url: 'https://example.com/mew_slut/classes',
    );
    // 30 url + 7 trust
    expect(SearchParser.smartScore(item, 'mew slut'), 37);
    expect(SearchParser.smartScore(item, 'mewslut'), 37);
  });

  test('consensus capped at +30', () {
    final item = v('Valerica Steele special');
    expect(
      SearchParser.smartScore(item, 'valerica steele', sourcesCount: 2),
      42,
    );
    expect(
      SearchParser.smartScore(item, 'valerica steele', sourcesCount: 9),
      57,
    );
  });

  test('trust clamped to [0,1]', () {
    final item = v('Valerica Steele special');
    expect(SearchParser.smartScore(item, 'valerica steele', trust: 5), 30);
    expect(SearchParser.smartScore(item, 'valerica steele', trust: -2), 20);
  });

  test('addBatch: tiers inside batch, late batch appends below', () {
    final r = StableResults(const [], 'valerica steele');
    r.addBatch([
      v('Random intruder title', url: 'https://a.example.com/1'),
      v('Valerica Steele one', url: 'https://a.example.com/2'),
    ]);
    expect(r.items.map((e) => e.title).toList(), [
      'Valerica Steele one',
      'Random intruder title',
    ]);
    // Late confirmed hit appends; shown order frozen (page 1 preserved).
    r.addBatch([
      v(
        'Late real hit',
        url: 'https://b.example.com/valerica-steele',
        channel: 'Valerica Steele',
      ),
    ]);
    expect(r.items.map((e) => e.title).toList(), [
      'Valerica Steele one',
      'Random intruder title',
      'Late real hit',
    ]);
  });

  test('consensus across hosts in one batch lifts the shared video', () {
    final r = StableResults(const [], 'valerica steele');
    r.addBatch([
      v('Shared scene', url: 'https://a.example.com/valerica-steele-x'),
      v('Shared scene', url: 'https://b.example.com/valerica-steele-x'),
      v('Solo title hit Valerica Steele', url: 'https://a.example.com/3'),
    ]);
    // Shared: 30 url + 15 consensus + 7 trust = 52 confirmed, deduped
    // to one copy; solo title hit: 27 probable.
    expect(r.items.length, 2);
    expect(r.items.first.title, 'Shared scene');
    expect(r.items.first.score, 52);
  });
}
