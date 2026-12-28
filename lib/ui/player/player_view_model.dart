import 'package:flutter/foundation.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';

import 'package:tunomize/domain/models/track.dart';

class PlayerViewModel extends ChangeNotifier {
  PlayerViewModel({required PlaybackRepository playbackRepository, required}) {
    _playbackRepository = playbackRepository;
    _timeline.addListener(_syncTimeline);
    _syncTimeline();
    bindToSelectedTrackListener();
  }

  late final PlaybackRepository _playbackRepository;

  ValueListenable<Track?> get selectedTrack => _playbackRepository.currentTrack;
  ValueListenable<TrackStatus> get selectedTrackStatus =>
      _playbackRepository.status;
  ValueListenable<Uint8List?> get selectedAlbumCover =>
      _playbackRepository.currentAlbumCover;
  ValueListenable<double> get currentVolume =>
      _playbackRepository.currentVolume;

  // Lyrics and audio analysis use timestamps in the original file.
  ValueListenable<Duration> get sourcePosition =>
      _playbackRepository.activeTrackPosition;
  final _position = ValueNotifier(Duration.zero);
  final _duration = ValueNotifier(Duration.zero);
  ValueListenable<Duration> get activeTrackPosition => _position;
  ValueListenable<Duration> get activeTrackDuration => _duration;
  bool _isClip = false;
  bool get isClip => _isClip;
  void continueSong() => _playbackRepository.continueSong();
  late final _timeline = Listenable.merge([
    _playbackRepository.queueChanged,
    sourcePosition,
    _playbackRepository.activeTrackDuration,
    _playbackRepository.currentIndex,
    selectedTrack,
  ]);

  void _syncTimeline() {
    final clip = _playbackRepository.currentClip;
    final changed = _isClip != (clip != null);
    _isClip = clip != null;
    if (clip == null) {
      _duration.value = _playbackRepository.activeTrackDuration.value;
      _position.value = sourcePosition.value;
    } else {
      final length = clip.end - clip.start;
      _duration.value = Duration(milliseconds: length);
      _position.value = Duration(
        milliseconds: (sourcePosition.value.inMilliseconds - clip.start).clamp(
          0,
          length,
        ),
      );
    }
    if (changed) notifyListeners();
  }

  void onTrackSelect() {
    notifyListeners();
  }

  void bindToSelectedTrackListener() {
    _playbackRepository.currentIndex.addListener(onTrackSelect);
    selectedAlbumCover.addListener(onTrackSelect);
  }

  @override
  void dispose() {
    _timeline.removeListener(_syncTimeline);
    _position.dispose();
    _duration.dispose();
    selectedAlbumCover.removeListener(onTrackSelect);
    _playbackRepository.currentIndex.removeListener(onTrackSelect);
    super.dispose();
  }

  void toggleTrackStatus() {
    switch (_playbackRepository.status.value) {
      case TrackStatus.PAUSED:
        _playbackRepository.play();
        break;
      case TrackStatus.PLAYING:
        _playbackRepository.pause();
        break;
    }
  }

  void next() {
    _playbackRepository.nextTrack();
  }

  void previous() {
    _playbackRepository.previousTrack();
  }

  void seekTo(Duration targetPosition) {
    final start = _playbackRepository.currentClip?.start ?? 0;
    seekSource(targetPosition + Duration(milliseconds: start));
  }

  void seekSource(Duration targetPosition) {
    _playbackRepository.seek(targetPosition);
  }

  void adjustVolume(double targetVolume) {
    _playbackRepository.setVolume(targetVolume);
  }
}
