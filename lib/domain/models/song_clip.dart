import 'dart:math';
import 'track.dart';

typedef SongClip = ({String path, int start, int end});

SongClip randomClip(Track song, {Random? random}) {
  final total = song.duration.inMilliseconds;
  if (total <= 0) throw ArgumentError('Unknown song duration');
  final length = min(total, 15000);
  final start = (random ?? Random()).nextInt(total - length + 1);
  return (path: song.path, start: start, end: start + length);
}
