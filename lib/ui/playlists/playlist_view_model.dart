import 'package:flutter/foundation.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';

class PlaylistViewModel extends ChangeNotifier {
  PlaylistViewModel({
    required PlaylistsRepository repository,
    required PlaybackRepository playbackRepository,
  }) : _repository = repository,
       _playback = playbackRepository {
    _repository.addListener(notifyListeners);
    _playback.currentTrack.addListener(notifyListeners);
  }
  final PlaylistsRepository _repository;
  final PlaybackRepository _playback;
  List<Playlist> get playlists => _repository.playlists;
  List<Playlist> get userPlaylists =>
      playlists.where((playlist) => !playlist.isSystemPlaylist).toList();
  bool isLiked(Track track) => _repository.isLiked(track);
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
  Future<void> create(String name) => _repository.create(name);
  Future<void> rename(Playlist playlist, String name) =>
      _repository.rename(playlist, name);
  Future<void> saveArtwork(Playlist playlist, Uint8List image) =>
      _repository.saveArtwork(playlist, image);
  Future<void> delete(Playlist playlist) => _repository.delete(playlist);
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
    }
  }

  @override
  void dispose() {
    _repository.removeListener(notifyListeners);
    _playback.currentTrack.removeListener(notifyListeners);
    super.dispose();
  }
}
