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

    // Load last selected track.
    storageService.loadSelectedTrack().then((selectedTrack) {
      if (selectedTrack != null) {
        _currentTrack.value = selectedTrack;
      }
    });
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

  void setQueue(List<Track> tracks, {int startIndex = 0}) async {
    _queue.clear();
    _queue.addAll(tracks);
    playAtIndex(startIndex);
  }

  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;

    // Update current index.
    _currentIndex.value = index;

    // Update current track.
    final track = _queue[index];
    _currentTrack.value = track;

    // Update current album cover.
    _currentAlbumCover.value = _fileService.getAlbumCover(track);

    await _musicPlayerService.selectTrack(track);
    _musicPlayerService.play();

    _status.value = TrackStatus.PLAYING;
    _storageService.saveSelectedTrack(track);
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
