import 'package:flutter/foundation.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';

import 'package:tunomize/domain/models/track.dart';

class PlayerViewModel extends ChangeNotifier {
  PlayerViewModel({required PlaybackRepository playbackRepository, required}) {
    _playbackRepository = playbackRepository;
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

  ValueListenable<Duration> get activeTrackPosition =>
      _playbackRepository.activeTrackPosition;
  ValueListenable<Duration> get activeTrackDuration =>
      _playbackRepository.activeTrackDuration;

  void onTrackSelect() {
    notifyListeners();
  }

  void bindToSelectedTrackListener() {
    _playbackRepository.currentIndex.addListener(onTrackSelect);
    selectedAlbumCover.addListener(onTrackSelect);
  }

  @override
  void dispose() {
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
    _playbackRepository.seek(targetPosition);
  }

  void adjustVolume(double targetVolume) {
    _playbackRepository.setVolume(targetVolume);
  }
}
