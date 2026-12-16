import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/assets/constants.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/data/services/music_player_service.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';

class PlaybackRepository {
  PlaybackRepository({
    required FileService fileService,
    required MusicPlayerService musicPlayerService,
    required StorageService storageService,
    required TracksRepository tracksRepository,
    required PlaylistsRepository playlistsRepository,
  }) {
    _fileService = fileService;
    _musicPlayerService = musicPlayerService;
    _storageService = storageService;
    _tracksRepository = tracksRepository;
    _playlistsRepository = playlistsRepository;

    _queue = [];
    _currentIndex = ValueNotifier<int?>(null);
    _currentTrack = ValueNotifier<Track?>(null);
    _currentAlbumCover = ValueNotifier<Uint8List?>(null);
    _currentVolume = ValueNotifier<double>(1.0);

    // Listen for playback events
    _musicPlayerService.positionStream.listen((position) {
      _activeTrackPosition.value = position;
      if (position.inSeconds - _lastSavedPositionSeconds >= 5) {
        _lastSavedPositionSeconds = position.inSeconds;
        savePlaybackState();
      }
    });

    _musicPlayerService.durationStream.listen((duration) {
      if (duration != null) _activeTrackDuration.value = duration;
    });

    // 🔑 Detect when track finishes
    _musicPlayerService.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        nextTrack(); // autoplay next
      }
    });

  }

  /// Restores the last selected track once the library is ready. The track is
  /// loaded into the audio player but playback remains paused.
  Future<void> restoreLastTrack(List<Track> libraryTracks) async {
    final savedState = await _storageService.loadPlaybackState();
    if (savedState != null) {
      final paths = (savedState['queuePaths'] as List?)?.whereType<String>().toList() ?? [];
      final tracksByPath = {for (final track in libraryTracks) track.path: track};
      final restoredQueue = <Track>[];
      for (final path in paths) {
        final track = tracksByPath[path];
        if (track != null) {
          restoredQueue.add(track);
        } else {
          try {
            restoredQueue.add(_fileService.loadTrackDataFromPath(path));
          } catch (error) {
            debugPrint('Could not restore queued track $path: $error');
          }
        }
      }
      if (restoredQueue.isNotEmpty) {
        _queue..clear()..addAll(restoredQueue);
        final savedIndex = (savedState['currentIndex'] as num?)?.toInt() ?? 0;
        final index = savedIndex.clamp(0, restoredQueue.length - 1).toInt();
        _currentIndex.value = index;
        _currentTrack.value = restoredQueue[index];
        final savedVolume = (savedState['volume'] as num?)?.toDouble();
        if (savedVolume != null) {
          final volume = savedVolume.clamp(0.0, 1.0).toDouble();
          await _musicPlayerService.setVolume(volume);
          _currentVolume.value = volume;
        }
        try {
          _currentAlbumCover.value = _fileService.getAlbumCover(restoredQueue[index]);
          final duration = await _musicPlayerService.selectTrack(restoredQueue[index]);
          _activeTrackDuration.value = duration ?? Duration.zero;
          final milliseconds = (savedState['positionMilliseconds'] as num?)?.toInt() ?? 0;
          final position = milliseconds.clamp(0, _activeTrackDuration.value.inMilliseconds).toInt();
          await _musicPlayerService.adjustPosition(Duration(milliseconds: position));
          _activeTrackPosition.value = Duration(milliseconds: position);
          _lastSavedPositionSeconds = position ~/ 1000;
          _status.value = TrackStatus.PAUSED;
          return;
        } catch (error, stackTrace) {
          _status.value = TrackStatus.PAUSED;
          debugPrint('Could not restore playback state: $error\n$stackTrace');
        }
      }
    }

    final savedTrack = await _storageService.loadSelectedTrack();
    if (savedTrack == null) return;

    final libraryIndex = libraryTracks.indexWhere(
      (track) => track.path == savedTrack.path,
    );
    if (libraryIndex >= 0) {
      _queue
        ..clear()
        ..addAll(libraryTracks);
      _currentIndex.value = libraryIndex;
    } else {
      _queue
        ..clear()
        ..add(savedTrack);
      _currentIndex.value = 0;
    }

    _currentTrack.value = libraryIndex >= 0
        ? libraryTracks[libraryIndex]
        : savedTrack;
    try {
      _currentAlbumCover.value = _fileService.getAlbumCover(
        _currentTrack.value!,
      );
    } catch (error) {
      debugPrint('Could not read album art for ${savedTrack.path}: $error');
      _currentAlbumCover.value = null;
    }
    try {
      final duration = await _musicPlayerService.selectTrack(
        _currentTrack.value!,
      );
      _activeTrackDuration.value = duration ?? Duration.zero;
      _status.value = TrackStatus.PAUSED;
    } catch (error, stackTrace) {
      _status.value = TrackStatus.PAUSED;
      debugPrint('Could not restore ${savedTrack.path}: $error\n$stackTrace');
    }
  }

  // Queue and playback state
  List<Track> get queue => List.unmodifiable(_queue);
  ValueNotifier<int?> get currentIndex => _currentIndex;
  ValueNotifier<Track?> get currentTrack => _currentTrack;
  ValueNotifier<TrackStatus> get status => _status;
  ValueNotifier<Duration> get activeTrackPosition => _activeTrackPosition;
  ValueNotifier<Duration> get activeTrackDuration => _activeTrackDuration;
  ValueNotifier<Uint8List?> get currentAlbumCover => _currentAlbumCover;
  ValueNotifier<double> get currentVolume => _currentVolume;

  late final FileService _fileService;
  late final MusicPlayerService _musicPlayerService;
  late final StorageService _storageService;
  late final TracksRepository _tracksRepository;
  late final PlaylistsRepository _playlistsRepository;

  late final List<Track> _queue;
  late final ValueNotifier<int?> _currentIndex;
  late final ValueNotifier<Track?> _currentTrack;
  late final ValueNotifier<Uint8List?> _currentAlbumCover;
  late final ValueNotifier<double> _currentVolume;
  int _lastSavedPositionSeconds = -5;

  Future<void> savePlaybackState() async {
    if (_currentTrack.value == null || _currentIndex.value == null) return;
    await _storageService.savePlaybackState(
      queuePaths: _queue.map((track) => track.path).toList(),
      currentIndex: _currentIndex.value!,
      positionMilliseconds: _activeTrackPosition.value.inMilliseconds,
      volume: _currentVolume.value,
    );
    _storageService.saveSelectedTrack(_currentTrack.value!);
  }

  final ValueNotifier<TrackStatus> _status = ValueNotifier(TrackStatus.PAUSED);
  final ValueNotifier<Duration> _activeTrackPosition = ValueNotifier(
    Duration.zero,
  );
  final ValueNotifier<Duration> _activeTrackDuration = ValueNotifier(
    Duration.zero,
  );

  Future<void> setQueue(List<Track> tracks, {int startIndex = 0}) async {
    _queue.clear();
    _queue.addAll(tracks);
    await playAtIndex(startIndex);
  }

  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;

    // Update current index.
    _currentIndex.value = index;
    _activeTrackPosition.value = Duration.zero;
    _activeTrackDuration.value = Duration.zero;

    // Update current track.
    final track = _queue[index];
    _currentTrack.value = track;
    savePlaybackState();

    // Album art is optional; a malformed or unsupported tag must not prevent
    // the audio file itself from loading.
    try {
      _currentAlbumCover.value = _fileService.getAlbumCover(track);
    } catch (error) {
      debugPrint('Could not read album art for ${track.path}: $error');
      _currentAlbumCover.value = null;
    }

    try {
      await _musicPlayerService.selectTrack(track);
      try {
        await _tracksRepository.recordTrackPlayed(track);
        _currentTrack.value = track.clone();
        await _playlistsRepository.refreshMostPlayed();
      } catch (error, stackTrace) {
        debugPrint('Could not update play count for ${track.path}: $error\n$stackTrace');
      }
      await _musicPlayerService.play();
      _status.value = TrackStatus.PLAYING;
      _storageService.saveSelectedTrack(track);
      savePlaybackState();
    } catch (error, stackTrace) {
      _status.value = TrackStatus.PAUSED;
      debugPrint('Could not play ${track.path}: $error\n$stackTrace');
    }
  }

  void refreshTrackMetadata(Track track) {
    if (_currentTrack.value?.path == track.path) {
      _currentTrack.value = track.clone();
    }
  }

  void nextTrack() {
    if (_currentIndex.value == null) return;
    final nextIndex = _currentIndex.value! + 1;
    if (nextIndex < _queue.length) playAtIndex(nextIndex);
  }

  void previousTrack() {
    if (_currentIndex.value == null) return;

    if (_activeTrackPosition.value.inSeconds <
        PlaybackConstants.REQUIRED_SECONDS_TO_GO_TO_PREVIOUS) {
      final prevIndex = _currentIndex.value! - 1;
      if (prevIndex >= 0) playAtIndex(prevIndex);
    } else {
      seek(Duration(seconds: 0));
    }
  }

  void play() {
    _musicPlayerService.play();
    _status.value = TrackStatus.PLAYING;
  }

  void pause() {
    _musicPlayerService.pause();
    _status.value = TrackStatus.PAUSED;
    savePlaybackState();
  }

  void seek(Duration position) {
    _musicPlayerService.adjustPosition(position);
    _activeTrackPosition.value = position;
    _lastSavedPositionSeconds = position.inSeconds;
    savePlaybackState();
  }

  void setVolume(double targetVolume) {
    _musicPlayerService.setVolume(targetVolume);
    _currentVolume.value = targetVolume;
    savePlaybackState();
  }
}
