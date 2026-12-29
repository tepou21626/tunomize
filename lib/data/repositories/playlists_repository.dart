import 'package:tunomize/data/services/options.dart';
import 'dart:async';
import 'package:tunomize/domain/models/smart_rule.dart';
import 'package:flutter/foundation.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';

class PlaylistsRepository extends ChangeNotifier {
  PlaylistsRepository({
    required DatabaseService databaseService,
    required List<Track> Function() tracks,
    this.addedTimes,
  }) : _database = databaseService,
       _tracks = tracks {
    addedTimes?.addListener(_refreshRecent);
    _initialized = initialize();
  }

  final ValueListenable<Map<String, DateTime>>? addedTimes;
  int recentLimit = 50, recentDays = 7;
  void configureRecent(int limit, int days) {
    recentLimit = limit.clamp(1, 500);
    recentDays = days.clamp(1, 500);
    _refreshRecent();
  }

  Timer? _expiry;
  bool _disposed = false;
  final DatabaseService _database;
  final List<Track> Function() _tracks;
  late final Future<void> _initialized;
  Future<void> get initialized => _initialized;
  List<Playlist> _playlists = [];
  Set<String> _likedPaths = {};
  final Set<int> _systemPlaylistIds = {};
  int _mostPlayedLimit = 50;
  List<Playlist> get playlists => List.unmodifiable(_playlists.map(_resolve));

  Playlist _resolve(Playlist playlist) {
    final rule = playlist.rule;
    if (rule == null) return playlist;
    return Playlist(
      id: playlist.id,
      name: playlist.name,
      image: playlist.image,
      rule: rule,
      trackPaths: List.unmodifiable(
        _tracks()
            .where((track) => rule.matches(track, isLiked))
            .map((t) => t.path),
      ),
    );
  }

  Future<void> saveSmart(
    String name,
    SmartRule rule, {
    Playlist? editing,
  }) async {
    await _initialized;
    final value = name.trim();
    if (value.isEmpty ||
        _reserved(value) ||
        _playlists.any(
          (p) =>
              p.id != editing?.id &&
              p.name.toLowerCase() == value.toLowerCase(),
        )) {
      throw StateError('Choose a unique playlist name.');
    }
    if (editing != null && editing.rule == null) {
      throw StateError('Not a smart playlist');
    }
    final id = await _database.saveSmartPlaylist(
      value,
      rule.encode(),
      editing?.id,
    );
    if (_disposed) return;
    final item = Playlist(
      id: id,
      name: value,
      trackPaths: const [],
      rule: rule,
      image: editing?.image,
    );
    if (editing == null) {
      _playlists.add(item);
    } else {
      final index = _playlists.indexWhere((p) => p.id == id);
      if (index >= 0) _playlists[index] = item;
    }
    notifyListeners();
  }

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
      values.add(
        systemName == null
            ? Playlist(
                id: id,
                name: name,
                trackPaths: paths,
                rule: row['smartRule'] == null
                    ? null
                    : SmartRule.decode(row['smartRule'] as String),
                image: row['image'] as Uint8List?,
              )
            : SystemPlaylist(id: id, name: systemName, trackPaths: paths),
      );
    }
    await _ensureSystemPlaylist(values, Playlist.likedSongsName);
    await _ensureSystemPlaylist(values, Playlist.mostPlayedName);
    // Virtual playlist: never overwrite a user playlist with the same name.
    values.add(
      const SystemPlaylist(
        id: -1,
        name: Playlist.mostRecentName,
        trackPaths: [],
      ),
    );
    if (_disposed) return;
    _systemPlaylistIds
      ..clear()
      ..addAll(
        values
            .where((playlist) => playlist.isSystemPlaylist)
            .map((playlist) => playlist.id),
      );
    _playlists = values;
    _likedPaths = values.firstWhere((p) => p.isLikedSongs).trackPaths.toSet();
    _refreshRecent();
  }

  void _refreshRecent() {
    _expiry?.cancel();
    final index = _playlists.indexWhere((p) => p.isMostRecent);
    if (index < 0 || _disposed) return;
    final now = DateTime.now().toUtc();
    final times = addedTimes?.value ?? const <String, DateTime>{};
    final cutoff = now.subtract(Duration(days: recentDays));
    final candidates =
        times.keys.where((path) {
          final date = times[path]!;
          return date.isAfter(cutoff) && !date.isAfter(now);
        }).toList()..sort((a, b) {
          final order = times[b]!.compareTo(times[a]!);
          return order == 0 ? a.compareTo(b) : order;
        });
    final paths = List<String>.unmodifiable(candidates.take(recentLimit));
    _playlists[index] = SystemPlaylist(
      id: _playlists[index].id,
      name: Playlist.mostRecentName,
      trackPaths: paths,
    );
    if (paths.isNotEmpty) {
      final expires = times[paths.last]!.add(Duration(days: recentDays));
      _expiry = Timer(
        expires.difference(now) + const Duration(milliseconds: 1),
        _refreshRecent,
      );
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    addedTimes?.removeListener(_refreshRecent);
    super.dispose();
  }

  bool _reserved(String name) =>
      _systemNameFor(name) != null ||
      name.toLowerCase() == Playlist.mostRecentName.toLowerCase();

  String? _systemNameFor(String name) {
    for (final systemName in [
      Playlist.likedSongsName,
      Playlist.mostPlayedName,
    ]) {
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
    if (existing.name != name) {
      await _database.renamePlaylist(existing.id, name);
    }
    values[index] = SystemPlaylist(
      id: existing.id,
      name: name,
      trackPaths: existing.trackPaths,
    );
  }

  List<Track> tracksFor(Playlist playlist) {
    final rule = playlist.rule;
    if (rule != null) {
      return _tracks().where((song) => rule.matches(song, isLiked)).toList();
    }
    final byPath = {for (final track in _tracks()) track.path: track};
    return playlist.trackPaths
        .map((path) => byPath[path])
        .whereType<Track>()
        .toList();
  }

  Future<void> create(String name) async {
    await _initialized;
    if (_reserved(name.trim())) {
      throw StateError('That name is reserved for a system playlist.');
    }
    final id = await _database.createPlaylist(name.trim());
    _playlists = [
      ..._playlists,
      Playlist(id: id, name: name.trim(), trackPaths: const []),
    ];
    notifyListeners();
  }

  Future<void> rename(Playlist playlist, String name) async {
    if (_isSystemPlaylist(playlist)) {
      throw StateError('System playlists cannot be renamed.');
    }
    final value = name.trim();
    if (_reserved(value)) {
      throw StateError('That name is reserved for a system playlist.');
    }
    await _database.renamePlaylist(playlist.id, value);
    _playlists = _playlists
        .map(
          (p) => p.id == playlist.id
              ? Playlist(
                  id: p.id,
                  name: value,
                  trackPaths: p.trackPaths,
                  image: p.image,
                  rule: p.rule,
                )
              : p,
        )
        .toList();
    notifyListeners();
  }

  Future<void> saveArtwork(Playlist playlist, Uint8List image) async {
    if (_isSystemPlaylist(playlist)) {
      throw StateError('System artwork is fixed.');
    }
    await _database.savePlaylistArtwork(playlist.id, image);
    if (_disposed) return;
    final index = _playlists.indexWhere((p) => p.id == playlist.id);
    if (index < 0) return;
    final current = _playlists[index];
    _playlists[index] = Playlist(
      id: current.id,
      name: current.name,
      trackPaths: current.trackPaths,
      image: image,
      rule: current.rule,
    );
    notifyListeners();
  }

  Future<void> delete(Playlist playlist) async {
    if (_isSystemPlaylist(playlist)) return;
    await _database.deletePlaylist(playlist.id);
    _playlists = _playlists.where((p) => p.id != playlist.id).toList();
    notifyListeners();
  }

  Future<void> addTrack(Playlist playlist, Track track) =>
      addTracks(playlist, [track]);
  Future<void> likeTracks(List<Track> tracks) async {
    await _initialized;
    final liked = _playlists.firstWhere((p) => p.isLikedSongs);
    await _setPaths(liked, [...liked.trackPaths, ...tracks.map((t) => t.path)]);
  }

  Future<void> addTracks(Playlist playlist, List<Track> tracks) async {
    if (_isSystemPlaylist(playlist)) {
      throw StateError('Songs cannot be added manually to system playlists.');
    }
    await _setPaths(playlist, [
      ...playlist.trackPaths,
      ...tracks.map((t) => t.path),
    ]);
  }

  // Restore the exact previous order only if no later edits would be lost.
  Future<bool> undoAddition(Playlist before, Playlist after) async {
    if (before.id != after.id ||
        !_playlists.contains(after) ||
        _isSystemPlaylist(after) ||
        after.rule != null) {
      return false;
    }
    await _setPaths(after, before.trackPaths);
    return true;
  }

  Future<void> removeTrack(Playlist playlist, Track track) async {
    if (_isSystemPlaylist(playlist)) {
      throw StateError(
        'Songs cannot be removed manually from system playlists.',
      );
    }
    await _setPaths(
      playlist,
      playlist.trackPaths.where((p) => p != track.path).toList(),
    );
  }

  Future<void> reorder(Playlist playlist, int oldIndex, int newIndex) async {
    if (playlist.automaticallyOrdered ||
        (_isSystemPlaylist(playlist) && !playlist.isLikedSongs)) {
      throw StateError('This system playlist is automatically ordered.');
    }
    final paths = List<String>.from(playlist.trackPaths);
    final path = paths.removeAt(oldIndex);
    paths.insert(newIndex, path);
    await _setPaths(playlist, paths);
  }

  Future<void> _setPaths(Playlist playlist, List<String> paths) async {
    if (playlist.rule != null) {
      throw StateError('Edit the smart playlist rules instead.');
    }
    final distinct = paths.toSet();
    final unique = distinct.toList();
    await _database.setPlaylistTrackPaths(playlist.id, unique);
    _playlists = _playlists.map((p) {
      if (p.id != playlist.id) return p;
      if (p.isLikedSongs) _likedPaths = distinct;
      if (_isSystemPlaylist(p)) {
        return SystemPlaylist(id: p.id, name: p.name, trackPaths: unique);
      }
      return Playlist(
        id: p.id,
        name: p.name,
        trackPaths: unique,
        image: p.image,
      );
    }).toList();
    notifyListeners();
  }

  bool _isSystemPlaylist(Playlist playlist) =>
      playlist.isSystemPlaylist || _systemPlaylistIds.contains(playlist.id);

  bool isLiked(Track track) => _likedPaths.contains(track.path);

  Future<void> setMostPlayedLimit(int limit) async {
    _mostPlayedLimit = limit.clamp(1, 500).toInt();
    await refreshMostPlayed();
  }

  Future<void> refreshMostPlayed() async {
    await _initialized;
    final playlist = _playlists.firstWhere((item) => item.isMostPlayed);
    // Many tracks tie at one play. Normalize each tied title only once.
    final titles = <Track, String>{};
    String title(Track track) => titles[track] ??= sortKey(track.title);
    final rankedTracks =
        _tracks().where((track) => track.playCount > 0).toList()..sort((a, b) {
          final byCount = b.playCount.compareTo(a.playCount);
          if (byCount != 0) return byCount;
          final byTitle = title(a).compareTo(title(b));
          return byTitle != 0 ? byTitle : a.path.compareTo(b.path);
        });
    final paths = rankedTracks
        .take(_mostPlayedLimit)
        .map((track) => track.path)
        .toList();
    if (listEquals(playlist.trackPaths, paths)) {
      notifyListeners();
      return;
    }
    await _setPaths(playlist, paths);
  }

  Future<void> toggleLiked(Track track) async {
    await _initialized;
    final liked = _playlists.firstWhere((playlist) => playlist.isLikedSongs);
    if (isLiked(track)) {
      await _setPaths(
        liked,
        liked.trackPaths.where((path) => path != track.path).toList(),
      );
    } else {
      await _setPaths(liked, [...liked.trackPaths, track.path]);
    }
  }
}
