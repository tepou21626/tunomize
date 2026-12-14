class Track {
  String title;
  Duration duration;
  String artist;
  String path;
  String? album;
  DateTime? year;
  List<String>? genres;

  Track({
    required this.title,
    required this.duration,
    required this.artist,
    required this.path,
    this.album,
    this.year,
    this.genres
  });

   Track clone() {
    return Track(
      title: title,
      duration: duration,
      artist: artist,
      path: path,
      album: album,
      year: year,
      genres: genres == null ? null : List<String>.from(genres!),
    );
  }

  void copyFrom(Track track) {
    title = track.title;
    duration = track.duration;
    artist = track.artist;
    path = track.path;
    album = track.album;
    year = track.year;
    genres = track.genres;
  }
}

enum TrackStatus { PAUSED, PLAYING }
