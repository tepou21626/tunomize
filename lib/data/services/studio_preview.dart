import 'bluetooth_volume.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/domain/models/song_clip.dart';
import 'mp3_gain.dart';

/// Shared across Studio visits so the Windows audio backend stays alive.
class StudioPreview extends ChangeNotifier {
  StudioPreview(this._main, {AudioPlayer? player, this.protection})
    : _player =
          player ??
          AudioPlayer(
            androidAudioOffloadPreferences:
                const AndroidAudioOffloadPreferences(
                  audioOffloadMode: AndroidAudioOffloadMode.disabled,
                ),
          ) {
    _main.status.addListener(_mainChanged);
    _volume.addListener(_volumeChanged);
    _states = _player.playerStateStream.listen((_) {
      if (!active || loading) return;
      // A paused event from loading can arrive after play() has started.
      if (_player.processingState == ProcessingState.completed) {
        pause();
        position = Duration.zero;
      } else if (!_player.playing) {
        pause();
      }
    });
  }

  final BluetoothVolume? protection;
  ValueListenable<double> get _volume =>
      protection?.effective ?? _main.currentVolume;
  final PlaybackRepository _main;
  final AudioPlayer _player;
  late final StreamSubscription<PlayerState> _states;
  Future<void> _pending = Future.value();
  Timer? _debounce;
  StreamSubscription<Duration>? _clipPositions;
  Directory? _folder;
  (String, int)? _loaded;
  int _request = 0;
  bool active = false;
  bool loading = false;
  String? error;
  Duration position = Duration.zero;
  Duration? get duration => _player.duration;
  Stream<Duration> get positions => _player.positionStream;

  void _mainChanged() {
    if (active && _main.status.value == TrackStatus.PLAYING) pause();
  }

  void _volumeChanged() {
    // A route handoff silences previews too. Require a new preview tap.
    if (active && !loading && protection != null && _volume.value == 0) {
      pause();
      return;
    }
    if (active) unawaited(_player.setVolume(_volume.value));
  }

  void pause() {
    _clearClip();
    if (!loading && active) position = _player.position;
    _request++;
    _debounce?.cancel();
    active = loading = false;
    unawaited(_player.pause());
    notifyListeners();
  }

  Future<void> seek(Duration target) async {
    position = target;
    notifyListeners();
    final id = _request;
    try {
      if (_loaded != null) await _player.seek(target);
    } catch (e) {
      _fail(id, e);
    }
  }

  void _clearClip() {
    unawaited(_clipPositions?.cancel());
    _clipPositions = null;
  }

  void play(String path, int steps, {bool adjusting = false, SongClip? clip}) {
    if (adjusting && !active) return;
    _clearClip();
    if (active && !loading) position = _player.position;
    if (clip != null) position = Duration(milliseconds: clip.start);
    if (!adjusting) _main.pause();
    final id = ++_request;
    _debounce?.cancel();
    active = loading = true;
    error = null;
    notifyListeners();
    unawaited(_player.pause());
    _debounce = Timer(Duration(milliseconds: adjusting ? 220 : 0), () {
      _pending = _pending.then((_) => _start(id, path, steps, clip));
    });
  }

  Future<void> _start(int id, String path, int steps, SongClip? clip) async {
    if (id != _request) return;
    try {
      final newSource = _loaded != (path, steps);
      if (newSource) {
        await _release();
        if (id != _request) return;
        var source = path;
        if (steps != 0) {
          final bytes = await renderMp3(path, steps);
          if (id != _request) return;
          final folder = _folder = await Directory.systemTemp.createTemp(
            'tunomize-preview-',
          );
          source = '${folder.path}${Platform.pathSeparator}preview.mp3';
          await File(source).writeAsBytes(bytes);
        }
        if (id != _request) return;
        await _player.setFilePath(source);
        _loaded = (path, steps);
      }
      if (id != _request) return;
      final length = _player.duration;
      if (length != null && position >= length) {
        position = Duration.zero;
      }
      if (!newSource || position != Duration.zero) {
        await _player.seek(position);
      }
      final guard = protection;
      if (guard != null) {
        if (!await guard.prepare()) {
          if (id == _request) pause();
          return;
        }
        if (id != _request) return;
        guard.startFade();
      }
      await _player.setVolume(_volume.value);
      if (id != _request) return;
      loading = false;
      if (clip != null) {
        _clipPositions = positions.listen((value) {
          if (id == _request && value.inMilliseconds >= clip.end) pause();
        });
      }
      unawaited(_player.play().catchError((Object e) => _fail(id, e)));
      notifyListeners();
    } catch (e) {
      _fail(id, e);
    }
  }

  void _fail(int id, Object e) {
    if (id != _request) return;
    error = e is FormatException ? e.message : 'Could not preview this song.';
    pause();
  }

  Future<void> _release() async {
    final folder = _folder;
    _folder = null;
    if (_loaded != null) {
      _loaded = null;
      await _player.clearAudioSources();
    }
    if (folder != null) {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException catch (e) {
        debugPrint('Preview cleanup failed: $e');
      }
    }
  }

  Future<void> reset() {
    pause();
    position = Duration.zero;
    error = null;
    _pending = _pending.then((_) => _release()).catchError((Object e) {
      debugPrint('Could not release preview: $e');
    });
    return _pending;
  }

  @override
  void dispose() {
    _main.status.removeListener(_mainChanged);
    _volume.removeListener(_volumeChanged);
    unawaited(_states.cancel());
    reset();
    unawaited(_pending.then((_) => _player.dispose()));
    super.dispose();
  }
}
