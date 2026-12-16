class Playlist {
  static const String likedSongsName = 'Liked Songs';

  const Playlist({required this.id, required this.name, required this.trackPaths});

  bool get isLikedSongs => name == likedSongsName;

  final int id;
  final String name;
  /// Ordered file paths are stable across library rescans and persisted in SQLite.
  final List<String> trackPaths;
}
