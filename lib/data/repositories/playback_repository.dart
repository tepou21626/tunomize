import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/assets/constants.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/data/services/music_player_service.dart';
import 'package:tunomize/data/services/storage_service.dart';

class PlaybackRepository {
  PlaybackRepository({
    required FileService fileService,
    required MusicPlayerService musicPlayerService,
    required StorageService storageService,
  }) {
    _fileService = fileService;
    _musicPlayerService = musicPlayerService;
    _storageService = storageService;

    _queue = [];
    _currentIndex = ValueNotifier<int?>(null);
    _currentTrack = ValueNotifier<Track?>(null);
    _currentAlbumCover = ValueNotifier<Uint8List?>(null);
    _currentVolume = ValueNotifier<double>(1.0);

    // Listen for playback events
    _musicPlayerService.positionStream.listen((position) {
      _activeTrackPosition.value = position;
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

  late final List<Track> _queue;
  late final ValueNotifier<int?> _currentIndex;
  late final ValueNotifier<Track?> _currentTrack;
  late final ValueNotifier<Uint8List?> _currentAlbumCover;
  late final ValueNotifier<double> _currentVolume;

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
      await _musicPlayerService.play();
      _status.value = TrackStatus.PLAYING;
      _storageService.saveSelectedTrack(track);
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
  }

  void seek(Duration position) {
    _musicPlayerService.adjustPosition(position);
    _activeTrackPosition.value = position;
  }

  void setVolume(double targetVolume) {
    _musicPlayerService.setVolume(targetVolume);
    _currentVolume.value = targetVolume;
  }
}
