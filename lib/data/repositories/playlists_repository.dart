import 'package:flutter/foundation.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';

class PlaylistsRepository extends ChangeNotifier {
  PlaylistsRepository({required DatabaseService databaseService, required List<Track> Function() tracks})
      : _database = databaseService, _tracks = tracks {
    _initialized = initialize();
  }

  final DatabaseService _database;
  final List<Track> Function() _tracks;
  late final Future<void> _initialized;
  List<Playlist> _playlists = [];
  List<Playlist> get playlists => List.unmodifiable(_playlists);

  Future<void> initialize() async {
    final rows = await _database.getPlaylists();
    final values = <Playlist>[];
    for (final row in rows) {
      final id = row['id'] as int;
      values.add(Playlist(id: id, name: row['name'] as String, trackPaths: await _database.getPlaylistTrackPaths(id)));
    }
    final likedIndex = values.indexWhere(
      (playlist) => playlist.name.toLowerCase() == Playlist.likedSongsName.toLowerCase(),
    );
    if (likedIndex == -1) {
      final id = await _database.createPlaylist(Playlist.likedSongsName);
      values.add(Playlist(id: id, name: Playlist.likedSongsName, trackPaths: const []));
    } else if (values[likedIndex].name != Playlist.likedSongsName) {
      final liked = values[likedIndex];
      await _database.renamePlaylist(liked.id, Playlist.likedSongsName);
      values[likedIndex] = Playlist(id: liked.id, name: Playlist.likedSongsName, trackPaths: liked.trackPaths);
    }
    _playlists = values;
    notifyListeners();
  }

  List<Track> tracksFor(Playlist playlist) {
    final byPath = {for (final track in _tracks()) track.path: track};
    return playlist.trackPaths.map((path) => byPath[path]).whereType<Track>().toList();
  }

  Future<void> create(String name) async {
    if (name.trim().toLowerCase() == Playlist.likedSongsName.toLowerCase()) {
      throw StateError('Liked Songs is a reserved playlist name.');
    }
    final id = await _database.createPlaylist(name.trim());
    _playlists = [..._playlists, Playlist(id: id, name: name.trim(), trackPaths: const [])];
    notifyListeners();
  }
  Future<void> rename(Playlist playlist, String name) async {
    if (playlist.isLikedSongs) throw StateError('Liked Songs cannot be renamed.');
    final value = name.trim();
    await _database.renamePlaylist(playlist.id, value);
    _playlists = _playlists.map((p) => p.id == playlist.id ? Playlist(id: p.id, name: value, trackPaths: p.trackPaths) : p).toList();
    notifyListeners();
  }
  Future<void> delete(Playlist playlist) async {
    if (playlist.isLikedSongs) return;
    await _database.deletePlaylist(playlist.id);
    _playlists = _playlists.where((p) => p.id != playlist.id).toList();
    notifyListeners();
  }
  Future<void> addTrack(Playlist playlist, Track track) => _setPaths(playlist, [...playlist.trackPaths, track.path]);
  Future<void> removeTrack(Playlist playlist, Track track) => _setPaths(playlist, playlist.trackPaths.where((p) => p != track.path).toList());
  Future<void> reorder(Playlist playlist, int oldIndex, int newIndex) async {
    final paths = List<String>.from(playlist.trackPaths);
    if (newIndex > oldIndex) newIndex--;
    final path = paths.removeAt(oldIndex);
    paths.insert(newIndex, path);
    await _setPaths(playlist, paths);
  }
  Future<void> _setPaths(Playlist playlist, List<String> paths) async {
    final unique = paths.toSet().toList();
    await _database.setPlaylistTrackPaths(playlist.id, unique);
    _playlists = _playlists.map((p) => p.id == playlist.id ? Playlist(id: p.id, name: p.name, trackPaths: unique) : p).toList();
    notifyListeners();
  }

  bool isLiked(Track track) => _playlists
      .where((playlist) => playlist.isLikedSongs)
      .any((playlist) => playlist.trackPaths.contains(track.path));

  Future<void> toggleLiked(Track track) async {
    await _initialized;
    final liked = _playlists.firstWhere((playlist) => playlist.isLikedSongs);
    if (liked.trackPaths.contains(track.path)) {
      await removeTrack(liked, track);
    } else {
      await addTrack(liked, track);
    }
  }
}
