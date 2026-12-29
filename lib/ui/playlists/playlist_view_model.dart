import 'package:tunomize/data/services/options.dart';
import 'package:flutter/foundation.dart';
import 'package:tunomize/domain/models/smart_rule.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';

class PlaylistViewModel extends ChangeNotifier {
  PlaylistViewModel({
    required StorageService storage,
    required PlaylistsRepository repository,
    required PlaybackRepository playbackRepository,
  }) : _storage = storage,
       _repository = repository,
       _playback = playbackRepository {
    _repository.addListener(notifyListeners);
    _playback.currentTrack.addListener(notifyListeners);
    _restoreLastPlayed();
  }
  static const _lastPlayedKey = 'lastPlayedPlaylistId';
  final StorageService _storage;
  int? _lastPlayedId;
  bool _disposed = false;

  Future<void> clearLast() async {
    _lastPlayedId = null;
    notifyListeners();
    await _storage.savePreference(_lastPlayedKey, 0);
  }

  Playlist? get lastPlayedPlaylist =>
      playlists.where((p) => p.id == _lastPlayedId).firstOrNull;

  Future<void> _restoreLastPlayed() async {
    final id = await _storage.preference(_lastPlayedKey, 0);
    if (_disposed || _lastPlayedId != null || id == 0) return;
    _lastPlayedId = id;
    notifyListeners();
  }

  Future<void> _remember(int id) async {
    if (Option.private.enabled) return;
    _lastPlayedId = id;
    if (!_disposed) notifyListeners();
    await _storage.savePreference(_lastPlayedKey, id);
  }

  final PlaylistsRepository _repository;
  final PlaybackRepository _playback;
  List<Playlist> get playlists => _repository.playlists;
  List<Playlist> get userPlaylists => playlists
      .where((playlist) => !playlist.isSystemPlaylist && playlist.rule == null)
      .toList();
  bool isLiked(Track track) => _repository.isLiked(track);
  Future<void> likeTracks(List<Track> tracks) => _repository.likeTracks(tracks);
  Future<void> addTracks(Playlist playlist, List<Track> tracks) =>
      _repository.addTracks(playlist, tracks);
  Future<bool> undoAddition(Playlist before, Playlist after) =>
      _repository.undoAddition(before, after);
  Future<void> toggleLiked(Track track) => _repository.toggleLiked(track);
  Playlist? get activePlaylist {
    final queuePaths = _playback.queue.map((track) => track.path).toList();
    if (queuePaths.isEmpty) return null;
    for (final playlist in playlists) {
      if (playlist.trackPaths.length == queuePaths.length &&
          List.generate(
            queuePaths.length,
            (index) => playlist.trackPaths[index] == queuePaths[index],
          ).every((match) => match)) {
        return playlist;
      }
    }
    return null;
  }

  List<Track> tracksFor(Playlist playlist) => _repository.tracksFor(playlist);
  Future<void> saveSmart(String name, SmartRule rule, {Playlist? editing}) =>
      _repository.saveSmart(name, rule, editing: editing);
  Future<void> create(String name) => _repository.create(name);
  Future<void> rename(Playlist playlist, String name) =>
      _repository.rename(playlist, name);
  Future<void> saveArtwork(Playlist playlist, Uint8List image) =>
      _repository.saveArtwork(playlist, image);
  Future<void> delete(Playlist playlist) async {
    await _repository.delete(playlist);
    if (_lastPlayedId == playlist.id && lastPlayedPlaylist == null) {
      await _remember(0);
    }
  }

  Future<void> addTrack(Playlist playlist, Track track) =>
      _repository.addTrack(playlist, track);
  Future<void> removeTrack(Playlist playlist, Track track) =>
      _repository.removeTrack(playlist, track);
  Future<void> reorder(Playlist playlist, int oldIndex, int newIndex) =>
      _repository.reorder(playlist, oldIndex, newIndex);
  Future<void> play(
    Playlist playlist,
    int index, {
    List<Track>? displayed,
  }) async {
    final tracks = displayed ?? tracksFor(playlist);
    if (tracks.isNotEmpty && index >= 0 && index < tracks.length) {
      await _playback.setQueue(tracks, startIndex: index);
      if (playlist.id != _lastPlayedId) await _remember(playlist.id);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.removeListener(notifyListeners);
    _playback.currentTrack.removeListener(notifyListeners);
    super.dispose();
  }
}
