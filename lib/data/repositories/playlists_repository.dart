import 'package:flutter/foundation.dart';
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
  final Set<int> _systemPlaylistIds = {};
  int _mostPlayedLimit = 50;
  List<Playlist> get playlists => List.unmodifiable(_playlists);

  Future<void> initialize() async {
    final rows = await _database.getPlaylists();
    final values = <Playlist>[];
    for (final row in rows) {
      final id = row['id'] as int;
      final name = row['name'] as String;
      final paths = await _database.getPlaylistTrackPaths(id);
      final systemName = _systemNameFor(name);
      if (systemName != null && name != systemName) {
        await _database.renamePlaylist(id, systemName);
      }
      values.add(systemName == null
          ? Playlist(id: id, name: name, trackPaths: paths)
          : SystemPlaylist(id: id, name: systemName, trackPaths: paths));
    }
    await _ensureSystemPlaylist(values, Playlist.likedSongsName);
    await _ensureSystemPlaylist(values, Playlist.mostPlayedName);
    _systemPlaylistIds
      ..clear()
      ..addAll(values.where((playlist) => playlist.isSystemPlaylist).map((playlist) => playlist.id));
    _playlists = values;
    notifyListeners();
  }

  String? _systemNameFor(String name) {
    for (final systemName in [Playlist.likedSongsName, Playlist.mostPlayedName]) {
      if (name.toLowerCase() == systemName.toLowerCase()) return systemName;
    }
    return null;
  }

  Future<void> _ensureSystemPlaylist(List<Playlist> values, String name) async {
    final index = values.indexWhere(
      (playlist) => playlist.name.toLowerCase() == name.toLowerCase(),
    );
    if (index == -1) {
      final id = await _database.createPlaylist(name);
      values.add(SystemPlaylist(id: id, name: name, trackPaths: const []));
      return;
    }
    final existing = values[index];
    if (existing.name != name) await _database.renamePlaylist(existing.id, name);
    values[index] = SystemPlaylist(
      id: existing.id,
      name: name,
      trackPaths: existing.trackPaths,
    );
  }

  List<Track> tracksFor(Playlist playlist) {
    final byPath = {for (final track in _tracks()) track.path: track};
    return playlist.trackPaths.map((path) => byPath[path]).whereType<Track>().toList();
  }

  Future<void> create(String name) async {
    if (_systemNameFor(name.trim()) != null) {
      throw StateError('That name is reserved for a system playlist.');
    }
    final id = await _database.createPlaylist(name.trim());
    _playlists = [..._playlists, Playlist(id: id, name: name.trim(), trackPaths: const [])];
    notifyListeners();
  }
  Future<void> rename(Playlist playlist, String name) async {
    if (_isSystemPlaylist(playlist)) throw StateError('System playlists cannot be renamed.');
    final value = name.trim();
    await _database.renamePlaylist(playlist.id, value);
    _playlists = _playlists.map((p) => p.id == playlist.id ? Playlist(id: p.id, name: value, trackPaths: p.trackPaths) : p).toList();
    notifyListeners();
  }
  Future<void> delete(Playlist playlist) async {
    if (_isSystemPlaylist(playlist)) return;
    await _database.deletePlaylist(playlist.id);
    _playlists = _playlists.where((p) => p.id != playlist.id).toList();
    notifyListeners();
  }
  Future<void> addTrack(Playlist playlist, Track track) async {
    if (_isSystemPlaylist(playlist)) {
      throw StateError('Songs cannot be added manually to system playlists.');
    }
    await _setPaths(playlist, [...playlist.trackPaths, track.path]);
  }

  Future<void> removeTrack(Playlist playlist, Track track) async {
    if (_isSystemPlaylist(playlist)) {
      throw StateError('Songs cannot be removed manually from system playlists.');
    }
    await _setPaths(playlist, playlist.trackPaths.where((p) => p != track.path).toList());
  }
  Future<void> reorder(Playlist playlist, int oldIndex, int newIndex) async {
    if (playlist.isMostPlayed ||
        (_isSystemPlaylist(playlist) && !playlist.isLikedSongs)) {
      throw StateError('Most Played is automatically ordered by play count.');
    }
    final paths = List<String>.from(playlist.trackPaths);
    if (newIndex > oldIndex) newIndex--;
    final path = paths.removeAt(oldIndex);
    paths.insert(newIndex, path);
    await _setPaths(playlist, paths);
  }
  Future<void> _setPaths(Playlist playlist, List<String> paths) async {
    final unique = paths.toSet().toList();
    await _database.setPlaylistTrackPaths(playlist.id, unique);
    _playlists = _playlists.map((p) {
      if (p.id != playlist.id) return p;
      if (_isSystemPlaylist(p)) {
        return SystemPlaylist(id: p.id, name: p.name, trackPaths: unique);
      }
      return Playlist(id: p.id, name: p.name, trackPaths: unique);
    }).toList();
    notifyListeners();
  }

  bool _isSystemPlaylist(Playlist playlist) =>
      playlist.isSystemPlaylist || _systemPlaylistIds.contains(playlist.id);

  bool isLiked(Track track) => _playlists
      .where((playlist) => playlist.isLikedSongs)
      .any((playlist) => playlist.trackPaths.contains(track.path));

  Future<void> setMostPlayedLimit(int limit) async {
    _mostPlayedLimit = limit.clamp(1, 500).toInt();
    await refreshMostPlayed();
  }

  Future<void> refreshMostPlayed() async {
    await _initialized;
    final playlist = _playlists.firstWhere((item) => item.isMostPlayed);
    final rankedTracks = _tracks().where((track) => track.playCount > 0).toList()
      ..sort((a, b) {
        final byCount = b.playCount.compareTo(a.playCount);
        if (byCount != 0) return byCount;
        final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return byTitle != 0 ? byTitle : a.path.compareTo(b.path);
      });
    final paths = rankedTracks.take(_mostPlayedLimit).map((track) => track.path).toList();
    if (listEquals(playlist.trackPaths, paths)) {
      notifyListeners();
      return;
    }
    await _setPaths(playlist, paths);
  }

  Future<void> toggleLiked(Track track) async {
    await _initialized;
    final liked = _playlists.firstWhere((playlist) => playlist.isLikedSongs);
    if (liked.trackPaths.contains(track.path)) {
      await _setPaths(
        liked,
        liked.trackPaths.where((path) => path != track.path).toList(),
      );
    } else {
      await _setPaths(liked, [...liked.trackPaths, track.path]);
    }
  }
}
