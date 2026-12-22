class Track {
  String title;
  Duration duration;
  String artist;
  String path;
  String? album;
  DateTime? year;
  int? trackNumber;
  int? discNumber;

  int get albumDisc => discNumber ?? 1;
  List<String>? genres;
  List<String> tags;
  static List<String> parseTags(String text) {
    final seen = <String>{};
    return [
      for (final name in text.split(',').map((s) => s.trim()))
        if (name.isNotEmpty && seen.add(name.toLowerCase())) name,
    ];
  }

  int artworkRevision;
  int playCount;
  final DateTime addedAt;

  Track({
    required this.title,
    required this.duration,
    required this.artist,
    required this.path,
    this.album,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.genres,
    this.tags = const [],
    this.playCount = 0,
    this.artworkRevision = 0,
    DateTime? addedAt,
  }) : addedAt = addedAt ?? DateTime.now().toUtc();

  Track clone() {
    return Track(
      title: title,
      duration: duration,
      artist: artist,
      path: path,
      album: album,
      year: year,
      trackNumber: trackNumber,
      discNumber: discNumber,
      tags: tags.toList(),
      genres: genres == null ? null : List<String>.from(genres!),
      playCount: playCount,
      artworkRevision: artworkRevision,
      addedAt: addedAt,
    );
  }

  void copyFrom(Track track) {
    artworkRevision = track.artworkRevision;
    title = track.title;
    duration = track.duration;
    artist = track.artist;
    path = track.path;
    album = track.album;
    year = track.year;
    trackNumber = track.trackNumber;
    discNumber = track.discNumber;
    genres = track.genres;
    tags = track.tags.toList();
    playCount = track.playCount;
  }
}

enum TrackStatus { PAUSED, PLAYING }
