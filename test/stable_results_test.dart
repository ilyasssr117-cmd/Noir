import 'package:flutter_test/flutter_test.dart';
import 'package:noir/models.dart';
import 'package:noir/search.dart';

VideoItem v(String title, int score, {int seconds = 600}) => VideoItem(
  title: title,
  url: 'https://example.com/${title.replaceAll(' ', '-')}',
  thumb: 'https://example.com/t.jpg',
  seconds: seconds,
  score: score,
);

void main() {
  test('first batch sorted by score (exact phrase on top)', () {
    final r = StableResults();
    r.addBatch([v('weak match', 100), v('exact phrase', 900)]);
    expect(r.items.first.title, 'exact phrase');
  });

  test('late arrivals append below, never reorder displayed items', () {
    final r = StableResults();
    r.addBatch([v('first shown', 100), v('second shown', 90)]);
    final before = r.items.map((e) => e.title).toList();
    // A late exact-phrase hit must not jump above what user is seeing.
    r.addBatch([v('late exact', 1000), v('late other', 500)]);
    expect(r.items.map((e) => e.title).take(2).toList(), before);
    expect(r.items[2].title, 'late exact');
    expect(r.items.length, 4);
  });

  test('cached seed order frozen, network appends only', () {
    final seed = [v('cached one', 10), v('cached two', 10)];
    final r = StableResults(seed);
    r.addBatch([v('fresh high', 1000)]);
    expect(r.items.map((e) => e.title).toList(), [
      'cached one',
      'cached two',
      'fresh high',
    ]);
  });

  test('duplicate title+duration never replaces displayed item', () {
    final r = StableResults();
    r.addBatch([v('same title', 100)]);
    final dup = VideoItem(
      title: 'same title',
      url: 'https://other.example.com/x',
      thumb: 'https://example.com/t.jpg',
      seconds: 610,
      score: 1000,
    );
    expect(r.addBatch([dup]), isFalse);
    expect(r.items.single.url, contains('example.com/same-title'));
  });
}
