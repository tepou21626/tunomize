import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/services/music_player_service.dart';

/// Shares the app's single player and queue with Android for the engine lifetime.
class PlaybackHandler extends BaseAudioHandler {
  PlaybackRepository? _repository;
  bool _stopped = true;

  void attach(PlaybackRepository repository, MusicPlayerService player) {
    _repository = repository;
    repository.currentTrack.addListener(_updateMetadata);
    repository.activeTrackDuration.addListener(_updateMetadata);
    repository.activeTrackPosition.addListener(_checkPosition);
    _updateMetadata();
    player.playerStateStream.listen((state) {
      final playing =
          state.playing && state.processingState != ProcessingState.completed;
      if (playing) _stopped = false;
      if (_stopped) return;
      playbackState.add(
        PlaybackState(
          controls: [
            MediaControl.skipToPrevious,
            playing ? MediaControl.pause : MediaControl.play,
            MediaControl.skipToNext,
            MediaControl.stop,
          ],
          androidCompactActionIndices: const [0, 1, 2],
          systemActions: const {MediaAction.seek},
          processingState: switch (state.processingState) {
            ProcessingState.idle => AudioProcessingState.idle,
            ProcessingState.loading => AudioProcessingState.loading,
            ProcessingState.buffering => AudioProcessingState.buffering,
            ProcessingState.ready => AudioProcessingState.ready,
            ProcessingState.completed => AudioProcessingState.completed,
          },
          playing: playing,
          updatePosition: repository.activeTrackPosition.value,
        ),
      );
    });
  }

  void _updateMetadata() {
    final repository = _repository!;
    final track = repository.currentTrack.value;
    if (track == null) return;
    final duration = repository.activeTrackDuration.value;
    mediaItem.add(
      MediaItem(
        id: track.path,
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: duration > Duration.zero ? duration : track.duration,
      ),
    );
  }

  // Android interpolates elapsed time. Only correct seeks and clock drift.
  void _checkPosition() {
    if (_stopped) return;
    final state = playbackState.value;
    final position = _repository!.activeTrackPosition.value;
    if (!state.playing ||
        (state.position - position).abs() > const Duration(milliseconds: 500)) {
      playbackState.add(state.copyWith(updatePosition: position));
    }
  }

  @override
  Future<void> play() async {
    if (_repository?.currentTrack.value != null) _repository!.play();
  }

  @override
  Future<void> pause() async => _repository?.pause();
  @override
  Future<void> seek(Duration position) async => _repository?.seek(position);
  @override
  Future<void> skipToNext() async => _repository?.nextTrack();
  @override
  Future<void> skipToPrevious() async => _repository?.previousTrack();

  @override
  Future<void> stop() async {
    _stopped = true;
    _repository?.pause();
    playbackState.add(
      playbackState.value.copyWith(
        playing: false,
        processingState: AudioProcessingState.idle,
      ),
    );
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!playbackState.value.playing) await stop();
  }
}
