class Playlist {
  const Playlist({required this.id, required this.name, required this.trackPaths});

  final int id;
  final String name;
  /// Ordered file paths are stable across library rescans and persisted in SQLite.
  final List<String> trackPaths;
}
