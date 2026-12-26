import 'dart:math';
import 'models/track.dart';

Map<String, List<Track>> discoveryMixes(
  List<Track> songs,
  List<Map<String, Object?>> events,
  bool Function(Track) liked, {
  Track? seed,
  DateTime? today,
  Random? random,
}) {
  final now = today ?? DateTime.now();
  final rng = random ?? Random();
  final cutoff = DateTime(now.year, now.month - 3, now.day);
  final lastYear = <String>{}, recent = <String>{}, older = <String>{};
  for (final event in events) {
    final path = event['path'] as String;
    final date = DateTime.tryParse(event['day'] as String);
    if (date == null) continue;
    if (date.year == now.year - 1 && date.month == now.month) {
      lastYear.add(path);
    }
    (date.isBefore(cutoff) ? older : recent).add(path);
  }
  final albums = <(String, String), List<Track>>{};
  final favorites = <String>{};
  final likes = <Track>[];
  for (final t in songs) {
    if (liked(t)) {
      favorites.add(t.artist);
      likes.add(t);
    }
    if (t.album?.trim().isNotEmpty == true) {
      (albums[(t.artist, t.album!)] ??= []).add(t);
    }
  }
  final records = albums.values.toList()..shuffle(rng);
  List<Track> ordered(List<Track> tracks) => tracks
    ..sort((a, b) {
      final disc = a.albumDisc.compareTo(b.albumDisc);
      return disc == 0
          ? (a.trackNumber ?? 9999).compareTo(b.trackNumber ?? 9999)
          : disc;
    });
  final unfinished = records
      .where(
        (a) => a.any((t) => t.playCount > 0) && a.any((t) => t.playCount == 0),
      )
      .firstOrNull;
  List<Track> pick(Iterable<Track> list) =>
      (list.toList()..shuffle(rng)).take(30).toList();
  final result = {
    'Forgotten favorites': pick(
      likes.where((t) => older.contains(t.path) && !recent.contains(t.path)),
    ),
    'Deep cuts': pick(
      songs.where(
        (t) => favorites.contains(t.artist) && t.playCount <= 1 && !liked(t),
      ),
    ),
    'Time machine': pick(songs.where((t) => lastYear.contains(t.path))),
    if (unfinished != null)
      'Finish the album': ordered(
        unfinished,
      ).where((t) => t.playCount == 0).toList(),
    if (records.isNotEmpty) 'Album roulette': ordered(records.first),
    'Never played': pick(songs.where((t) => t.playCount == 0)),
  };
  if (seed != null) {
    final genres = seed.genres?.map((g) => g.toLowerCase()).toSet() ?? {};
    final tags = seed.tags.map((g) => g.toLowerCase()).toSet();
    int score(Track t) =>
        (t.artist == seed.artist ? 3 : 0) +
        (t.genres?.where((g) => genres.contains(g.toLowerCase())).length ?? 0) *
            2 +
        t.tags.where((g) => tags.contains(g.toLowerCase())).length * 3 +
        (seed.year != null &&
                t.year != null &&
                (seed.year!.year - t.year!.year).abs() <= 2
            ? 1
            : 0);
    final ranked =
        [
            for (final t in songs)
              if (t.path != seed.path) (score(t), t),
          ]
          ..shuffle(rng)
          ..sort((a, b) => b.$1.compareTo(a.$1));
    result['Song radio'] = ranked
        .where((item) => item.$1 > 0)
        .take(30)
        .map((item) => item.$2)
        .toList();
  }
  return result;
}
