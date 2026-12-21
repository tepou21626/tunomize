import 'dart:convert';

typedef Lyric = ({Duration time, String text});

List<Lyric> parseLyrics(String source) {
  final offset =
      int.tryParse(
        RegExp(
              r'\[offset:\s*([+-]?\d{1,9})\]',
              caseSensitive: false,
            ).firstMatch(source)?[1] ??
            '',
      ) ??
      0;
  final stamp = RegExp(r'\[(\d{1,5}):([0-5]\d)(?:[.:](\d{1,3}))?\]');
  final lines = <int, String>{};
  for (final line in const LineSplitter().convert(source)) {
    final stamps = stamp.allMatches(line).toList();
    if (stamps.isEmpty) continue;
    final text = line.substring(stamps.last.end).trim();
    for (final m in stamps) {
      final ms =
          int.parse(m[1]!) * 60000 +
          int.parse(m[2]!) * 1000 +
          int.parse((m[3] ?? '').padRight(3, '0')) -
          offset;
      lines.update(ms, (previous) => '$previous\n$text', ifAbsent: () => text);
    }
  }
  return [
    for (final ms in lines.keys.toList()..sort())
      (time: Duration(milliseconds: ms), text: lines[ms]!),
  ];
}

int lyricIndex(List<Lyric> lines, Duration position) {
  var low = 0, high = lines.length;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    if (lines[mid].time <= position) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  return low - 1;
}
