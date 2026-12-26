import 'package:tunomize/data/services/options.dart';
import 'dart:async';
import 'dart:io';
import 'equalizer.dart';
import 'audio_profile.dart';
import 'tag_file.dart';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/domain/models/track.dart';

class MusicPlayerService {
  MusicPlayerService({AudioPlayer Function() createPlayer = _create})
    : _createPlayer = createPlayer,
      _player = createPlayer() {
    _listen(_player);
  }
  final AudioPlayer Function() _createPlayer;
  final _profiles = Expando<AudioProfile>();
  final _gain = Expando<double>();
  Duration? _end(AudioPlayer player, Duration? duration) {
    final tail = _profiles[player]?.outro ?? Duration.zero;
    return duration != null && tail < duration ? duration - tail : duration;
  }

  Future<Duration?> _load(AudioPlayer p, String path, int generation) async {
    final mp3 = path.toLowerCase().endsWith('.mp3');
    final gain = Option.replayGain.enabled && mp3
        ? await replayGain(path)
        : 1.0;
    final profile = Option.silence.enabled && mp3
        ? await analyzeTrack(path)
        : unchanged;
    if (generation != _generation || p != _player) return null;
    _profiles[p] = Option.silence.enabled ? profile : unchanged;
    final duration = await p.setFilePath(path);
    if (generation != _generation || p != _player) return null;
    if ((_gain[p] ?? 1.0) != gain) {
      _gain[p] = gain;
      await setVolume(_volume);
    }
    if (generation == _generation &&
        Option.silence.enabled &&
        profile.intro > Duration.zero) {
      await p.seek(profile.intro);
    }
    return _end(p, duration);
  }

  AudioPlayer _player;
  // Avoid ExoPlayer's encoded offload path on devices that fail on resume.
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
  // MPV can still send wakeups after media_kit closes its native callback.
  // Keep the two Windows players alive for the lifetime of this service.
  AudioPlayer? _standby;
  Future<void> _parked = Future.value();
  Timer? _timer;
  double _volume = 1, _mix = 1;
  AudioPlayer get _visible => _outgoing ?? _player;
  void Function(Duration, Duration?)? _handoff;
  void _listen(AudioPlayer source) {
    if (Platform.isAndroid) {
      source.androidAudioSessionIdStream.listen(
        (id) => equalizer.session(source, id),
        onDone: () => equalizer.session(source, null),
      );
    }
    const interval = Duration(milliseconds: 100);
    source
        .createPositionStream(minPeriod: interval, maxPeriod: interval)
        .listen((p) {
          if (source != _visible) return;
          _positions.add(p);
          final end = source.duration;
          final tail = _profiles[source]?.outro ?? Duration.zero;
          if (tail > Duration.zero &&
              end != null &&
              end > tail &&
              p >= end - tail &&
              p < end &&
              source.playing &&
              _outgoing == null) {
            unawaited(source.seek(end));
          }
        });
    source.durationStream.listen((d) {
      if (source == _visible) _durations.add(_end(source, d));
    });
    source.playerStateStream.listen((state) {
      if (source != _visible) return;
      if (source == _outgoing &&
          state.processingState == ProcessingState.completed) {
        if (_timer != null) _finish();
        return;
      }
      _states.add(state);
    });
  }

  Future<void> _park(AudioPlayer player) async {
    try {
      await Future.wait([player.setVolume(0), player.pause()]);
    } catch (error) {
      debugPrint('Could not pause outgoing player: $error');
    }
  }

  void cancelBlend() {
    final old = _outgoing;
    if (old == null) return;
    ++_generation;
    _handoff = null;
    _outgoing = _player;
    _player = old;
    _finish();
  }

  void _finish() {
    _timer?.cancel();
    _timer = null;
    final old = _outgoing;
    _outgoing = null;
    if (old != null) {
      if (Platform.isWindows) {
        _standby = old;
        _parked = _park(old);
      } else {
        unawaited(old.dispose());
      }
      _mix = 1;
      unawaited(_player.setVolume(_volume * (_gain[_player] ?? 1)));
      final handoff = _handoff;
      _handoff = null;
      handoff?.call(_player.position, _end(_player, _player.duration));
    }
  }

  int _generation = 0;
  Duration _overlap = Duration.zero;
  Future<Duration?> blend(
    Track track,
    Duration overlap, {
    required void Function(Duration position, Duration? duration) onHandoff,
  }) async {
    cancelBlend();
    _handoff = onHandoff;
    final generation = ++_generation;
    final old = _outgoing = _player;
    final reuse = _standby;
    _standby = null;
    final incoming = _player = reuse ?? _createPlayer();
    _mix = 0;
    _overlap = overlap;
    if (reuse == null) _listen(incoming);
    try {
      if (reuse != null) await _parked;
      if (generation != _generation) return null;
      // A pause during handoff may already have ended the overlap.
      await incoming.setVolume(_volume * _mix);
      if (incoming != _player || generation != _generation) return null;
      return await _load(incoming, track.path, generation);
    } catch (_) {
      if (generation == _generation && old == _outgoing) cancelBlend();
      rethrow;
    }
  }

  /// Plays active track if it is set.
  Future<void> play() {
    final old = _outgoing;
    if (old != null && _timer == null) {
      final start = old.position;
      final end = _end(old, old.duration) ?? (start + _overlap);
      final span = (end - start).inMicroseconds;
      _timer = Timer.periodic(const Duration(milliseconds: 35), (_) {
        final position = old.position;
        if (position >= end ||
            old.processingState == ProcessingState.completed) {
          _finish();
          return;
        }
        _mix = ((position - start).inMicroseconds / span).clamp(0.0, 1.0);
        unawaited(setVolume(_volume));
      });
    }
    return _player.play();
  }

  /// Pause track that is currently playing.
  Future<void> pause() {
    cancelBlend();
    return _player.pause();
  }

  /// Adjust music player volume.
  /// Value ranges from 0.0 to 1.0.
  Future<void> setVolume(double volume) {
    _volume = volume;
    final old = _outgoing;
    if (old != null) {
      unawaited(old.setVolume(volume * (1 - _mix) * (_gain[old] ?? 1)));
    }
    return _player.setVolume(volume * _mix * (_gain[_player] ?? 1));
  }

  Future<Duration?> selectTrack(Track track) {
    cancelBlend();
    _generation++;
    final file = File(track.path);
    if (!file.existsSync()) {
      debugPrint("File not found: ${track.path}");
      throw Error();
    }

    // Load local files through the player's file source instead of converting
    // the path to a file:// URL (which can be rejected by some platform
    // player backends).
    return _load(_player, file.path, _generation);
  }

  Future<void> adjustPosition(Duration? targetPosition) {
    cancelBlend();
    return _player.seek(
      Option.silence.enabled && targetPosition == Duration.zero
          ? (_profiles[_player]?.intro ?? Duration.zero)
          : targetPosition,
    );
  }
}
