import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/domain/models/track.dart';

class MusicPlayerService {
  // Avoid ExoPlayer's encoded offload path on devices that fail on resume.
  MusicPlayerService() {
    _listen();
  }
  AudioPlayer _player = _create();
  static AudioPlayer _create() => AudioPlayer(
    androidAudioOffloadPreferences: const AndroidAudioOffloadPreferences(
      audioOffloadMode: AndroidAudioOffloadMode.disabled,
    ),
  );
  final _positions = StreamController<Duration>.broadcast(sync: true);
  final _durations = StreamController<Duration?>.broadcast(sync: true);
  final _states = StreamController<PlayerState>.broadcast(sync: true);
  Stream<Duration> get positionStream => _positions.stream;
  Stream<Duration?> get durationStream => _durations.stream;
  Stream<PlayerState> get playerStateStream => _states.stream;
  AudioPlayer? _outgoing;
  Timer? _timer;
  double _volume = 1, _mix = 1;
  void _listen() {
    final source = _player;
    source.positionStream.listen((p) {
      if (source == _player) _positions.add(p);
    });
    source.durationStream.listen((d) {
      if (source == _player) _durations.add(d);
    });
    source.playerStateStream.listen((state) {
      if (source != _player) return;
      if (!state.playing && _timer != null) _finish();
      _states.add(state);
    });
  }

  void _finish() {
    _timer?.cancel();
    _timer = null;
    final old = _outgoing;
    _outgoing = null;
    if (old != null) {
      unawaited(old.dispose());
      _mix = 1;
      unawaited(_player.setVolume(_volume));
    }
  }

  int _generation = 0;
  Duration _overlap = Duration.zero;
  Future<Duration?> blend(Track track, Duration overlap) async {
    _finish();
    final generation = ++_generation;
    final old = _outgoing = _player;
    _player = _create();
    final incoming = _player;
    _mix = 0;
    _overlap = overlap;
    _listen();
    try {
      await incoming.setVolume(0);
      if (incoming != _player || generation != _generation) return null;
      return await incoming.setFilePath(track.path);
    } catch (_) {
      if (old == _outgoing) _finish();
      rethrow;
    }
  }

  /// Plays active track if it is set.
  Future<void> play() {
    final old = _outgoing;
    if (old != null && _timer == null) {
      final remaining = (old.duration ?? _overlap) - old.position;
      final ms = remaining.inMilliseconds.clamp(
        1,
        _overlap.inMilliseconds.clamp(1, 12000),
      );
      final clock = Stopwatch()..start();
      _timer = Timer.periodic(const Duration(milliseconds: 35), (_) {
        _mix = (clock.elapsedMilliseconds / ms).clamp(0.0, 1.0);
        if (_mix >= 1) {
          _finish();
          return;
        }
        unawaited(setVolume(_volume));
      });
    }
    return _player.play();
  }

  /// Pause track that is currently playing.
  Future<void> pause() {
    _finish();
    return _player.pause();
  }

  /// Adjust music player volume.
  /// Value ranges from 0.0 to 1.0.
  Future<void> setVolume(double volume) {
    _volume = volume;
    final old = _outgoing;
    if (old != null) unawaited(old.setVolume(volume * (1 - _mix)));
    return _player.setVolume(volume * _mix);
  }

  Future<Duration?> selectTrack(Track track) {
    _finish();
    _generation++;
    final file = File(track.path);
    if (!file.existsSync()) {
      debugPrint("File not found: ${track.path}");
      throw Error();
    }

    // Load local files through the player's file source instead of converting
    // the path to a file:// URL (which can be rejected by some platform
    // player backends).
    return _player.setFilePath(file.path);
  }

  Future<void> adjustPosition(Duration? targetPosition) {
    _finish();
    return _player.seek(targetPosition);
  }
}
