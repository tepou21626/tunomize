import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:tunomize/domain/models/track.dart';

class MusicPlayerService {
  final _player = AudioPlayer();
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<ProcessingState> get processingStateStream =>
      _player.processingStateStream;

  /// Plays active track if it is set.
  Future<void> play() {
    return _player.play();
  }

  /// Pause track that is currently playing.
  Future<void> pause() {
    return _player.pause();
  }

  /// Adjust music player volume.
  /// Value ranges from 0.0 to 1.0.
  Future<void> setVolume(double volume) {
    return _player.setVolume(volume);
  }

  Future<Duration?> selectTrack(Track track) {
    final file = File(track.path);
    if (!file.existsSync()) {
      print("File not found: ${track.path}");
      throw Error();
    }

    // Load local files through the player's file source instead of converting
    // the path to a file:// URL (which can be rejected by some platform
    // player backends).
    return _player.setFilePath(file.path);
  }

  Future<void> adjustPosition(Duration? targetPosition) {
    return _player.seek(targetPosition);
  }
}
