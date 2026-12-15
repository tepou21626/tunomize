import 'package:flutter/foundation.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';

class PlaylistsRepository extends ChangeNotifier {
  PlaylistsRepository({required DatabaseService databaseService, required List<Track> Function() tracks})
      : _database = databaseService, _tracks = tracks {
    initialize();
  }

  final DatabaseService _database;
  final List<Track> Function() _tracks;
  List<Playlist> _playlists = [];
  List<Playlist> get playlists => List.unmodifiable(_playlists);

  Future<void> initialize() async {
    final rows = await _database.getPlaylists();
    final values = <Playlist>[];
    for (final row in rows) {
      final id = row['id'] as int;
      values.add(Playlist(id: id, name: row['name'] as String, trackPaths: await _database.getPlaylistTrackPaths(id)));
    }
    _playlists = values;
    notifyListeners();
  }

  List<Track> tracksFor(Playlist playlist) {
    final byPath = {for (final track in _tracks()) track.path: track};
    return playlist.trackPaths.map((path) => byPath[path]).whereType<Track>().toList();
  }

  Future<void> create(String name) async {
    final id = await _database.createPlaylist(name.trim());
    _playlists = [..._playlists, Playlist(id: id, name: name.trim(), trackPaths: const [])];
    notifyListeners();
  }
  Future<void> rename(Playlist playlist, String name) async {
    final value = name.trim();
    await _database.renamePlaylist(playlist.id, value);
    _playlists = _playlists.map((p) => p.id == playlist.id ? Playlist(id: p.id, name: value, trackPaths: p.trackPaths) : p).toList();
    notifyListeners();
  }
  Future<void> delete(Playlist playlist) async {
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
}
