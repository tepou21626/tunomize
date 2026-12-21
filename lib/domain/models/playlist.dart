import 'dart:typed_data';

import 'smart_rule.dart';

class Playlist {
  static const String likedSongsName = 'Liked Songs';
  static const String mostRecentName = 'Most Recent';
  static const String mostPlayedName = 'Most Played';

  const Playlist({
    required this.id,
    required this.name,
    required this.trackPaths,
    this.image,
    this.rule,
  });

  bool get isLikedSongs => false;
  bool get isMostPlayed => false;
  bool get isMostRecent => false;
  final SmartRule? rule;
  bool get automaticallyOrdered => rule != null || isMostPlayed || isMostRecent;
  bool get isSystemPlaylist => false;

  final int id;
  final String name;
  final Uint8List? image;

  /// Ordered file paths are stable across library rescans and persisted in SQLite.
  final List<String> trackPaths;
}

class SystemPlaylist extends Playlist {
  const SystemPlaylist({
    required super.id,
    required super.name,
    required super.trackPaths,
  });

  @override
  bool get isLikedSongs => name == Playlist.likedSongsName;

  @override
  bool get isMostPlayed => name == Playlist.mostPlayedName;

  @override
  bool get isMostRecent => name == Playlist.mostRecentName;

  @override
  bool get isSystemPlaylist => true;
}
