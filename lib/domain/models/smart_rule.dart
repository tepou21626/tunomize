import 'dart:convert';
import 'track.dart';

class SmartRule {
  const SmartRule({
    this.artist = '',
    this.genre = '',
    this.tag = '',
    this.fromYear,
    this.toYear,
    this.minPlays,
    this.maxPlays,
    this.liked = false,
  });
  final String artist, genre, tag;
  final int? fromYear, toYear, minPlays, maxPlays;
  final bool liked;

  bool matches(Track song, bool Function(Track) isLiked) {
    if (liked && !isLiked(song)) return false;
    if (artist.isNotEmpty &&
        !song.artist.toLowerCase().contains(artist.toLowerCase())) {
      return false;
    }
    if (genre.isNotEmpty &&
        !(song.genres?.any(
              (g) => g.trim().toLowerCase() == genre.toLowerCase(),
            ) ??
            false)) {
      return false;
    }
    if (tag.isNotEmpty &&
        !song.tags.any((s) => s.toLowerCase() == tag.trim().toLowerCase())) {
      return false;
    }
    final year = song.year?.year;
    if (fromYear != null && (year == null || year < fromYear!)) return false;
    if (toYear != null && (year == null || year > toYear!)) return false;
    return song.playCount >= (minPlays ?? 0) &&
        (maxPlays == null || song.playCount <= maxPlays!);
  }

  String encode() => jsonEncode({
    'artist': artist,
    'genre': genre,
    'tag': tag,
    'fromYear': fromYear,
    'toYear': toYear,
    'minPlays': minPlays,
    'maxPlays': maxPlays,
    'liked': liked,
  });
  factory SmartRule.decode(String source) {
    final map = jsonDecode(source) as Map<String, dynamic>;
    return SmartRule(
      artist: map['artist'] as String,
      tag: map['tag'] as String? ?? '',
      genre: map['genre'] as String,
      fromYear: map['fromYear'] as int?,
      toYear: map['toYear'] as int?,
      minPlays: map['minPlays'] as int?,
      maxPlays: map['maxPlays'] as int?,
      liked: map['liked'] as bool,
    );
  }
}
