class VideoItem {
  final String title;
  final String url;
  final String thumb;
  final int seconds; // duration, always > 0 for search results
  final String referer;
  final int score;

  /// Channel / performer / model name(s) from the search card, when the
  /// source exposes them ('' when it does not). Smart-search signal:
  /// a performer can be in the video without being in the title.
  final String channel;

  /// Tag / category names from the search card, space-joined.
  final String tags;
  const VideoItem({
    required this.title,
    required this.url,
    required this.thumb,
    required this.seconds,
    this.referer = '',
    this.score = 0,
    this.channel = '',
    this.tags = '',
  });

  VideoItem copyWith({int? score}) => VideoItem(
    title: title,
    url: url,
    thumb: thumb,
    seconds: seconds,
    referer: referer,
    score: score ?? this.score,
    channel: channel,
    tags: tags,
  );

  String get duration {
    final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60;
    final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
    return '${h > 0 ? '$h:' : ''}$mm:${s.toString().padLeft(2, '0')}';
  }

  String get key => url.split('?').first.toLowerCase();

  /// Unicode-aware normalized title (Arabic/accented titles must not
  /// collapse to an empty dedupe key).
  String get titleKey => title
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  Map<String, dynamic> toJson() => {
    't': title,
    'u': url,
    'th': thumb,
    's': seconds,
    'r': referer,
    'c': channel,
    'g': tags,
  };
  factory VideoItem.fromJson(Map<String, dynamic> j) => VideoItem(
    title: (j['t'] ?? j['title'] ?? '').toString(),
    url: (j['u'] ?? j['url'] ?? '').toString(),
    thumb: (j['th'] ?? j['thumb'] ?? '').toString(),
    seconds:
        (j['s'] as num?)?.toInt() ??
        parseDuration((j['duration'] ?? '').toString()),
    referer: (j['r'] ?? j['referer'] ?? '').toString(),
    channel: (j['c'] ?? j['channel'] ?? '').toString(),
    tags: (j['g'] ?? j['tags'] ?? '').toString(),
  );
}

/// The one displayability rule, shared by fresh parsing, disk cache,
/// Store restoration and seed preparation: real URL, real thumbnail,
/// duration >= 30s. Restored items must re-pass it (a cache written by
/// an older build, or a missing duration defaulting to 0, must not
/// resurrect sub-30s results after restart).
bool isDisplayableResult(VideoItem v) =>
    v.url.trim().isNotEmpty && v.thumb.trim().isNotEmpty && v.seconds >= 30;

/// "12:46" / "1:02:03" / "25 min" / "25" (minutes) -> seconds, 0 if unknown.
int parseDuration(String raw) {
  final t = raw.trim().toLowerCase();
  if (t.isEmpty) return 0;
  final colon = RegExp(r'(\d{1,2}):([0-5]\d)(?::([0-5]\d))?').firstMatch(t);
  if (colon != null) {
    final a = int.parse(colon.group(1)!), b = int.parse(colon.group(2)!);
    final c = colon.group(3);
    return c == null ? a * 60 + b : a * 3600 + b * 60 + int.parse(c);
  }
  final hm = RegExp(r'(\d+)\s*h(?:ours?|rs?)?\s*(\d+)\s*m').firstMatch(t);
  if (hm != null) {
    return int.parse(hm.group(1)!) * 3600 + int.parse(hm.group(2)!) * 60;
  }
  final min = RegExp(r'(\d+(?:\.\d+)?)\s*(?:min|mins|minutes)\b').firstMatch(t);
  if (min != null) return (double.parse(min.group(1)!) * 60).round();
  final plain = double.tryParse(t);
  if (plain != null && plain > 0) {
    return (plain * 60).round(); // bare number = minutes
  }
  return 0;
}
