import 'dart:typed_data';
import 'package:flutter/foundation.dart' show mergeSort;

import 'package:tunomize/domain/models/track.dart';

class Album {
  const Album({required this.name, required this.songs, this.image});

  factory Album.ordered({
    required String name,
    required List<Track> songs,
    Uint8List? image,
  }) {
    final ordered = songs.toList();
    // Stable sort keeps the library order for ties and unnumbered songs.
    mergeSort<Track>(
      ordered,
      compare: (a, b) {
        final disc = a.albumDisc.compareTo(b.albumDisc);
        if (disc != 0) return disc;
        final x = a.trackNumber;
        final y = b.trackNumber;
        if (x == null) return y == null ? 0 : 1;
        return y == null ? -1 : x.compareTo(y);
      },
    );
    return Album(name: name, songs: List.unmodifiable(ordered), image: image);
  }

  final String name;
  final List<Track> songs;
  final Uint8List? image;

  List<String> get tags =>
      Track.parseTags(songs.expand((song) => song.tags).join(','));
  List<String> get genres {
    final seen = <String>{};
    return [
      for (final song in songs)
        for (final genre in song.genres ?? const <String>[])
          if (genre.trim().isNotEmpty && seen.add(genre.trim().toLowerCase()))
            genre.trim(),
    ];
  }
}
