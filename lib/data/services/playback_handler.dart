import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/services/music_player_service.dart';

/// Shares the app's single player and queue with Android for the engine lifetime.
class PlaybackHandler extends BaseAudioHandler {
  PlaybackRepository? _repository;
  // Android can send transport commands before the first Flutter frame.
  final _ready = Completer<void>();
  bool _stopped = true;
  File? _artwork;
  String? _artworkTrack;

  void connectHomeWidget([Future<void> Function(String?)? autoplay]) {
    const channel = MethodChannel('tunomize/widget');
    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'bluetoothRoute':
          await _repository?.protection?.routeChanged();
        case 'bluetoothAutoplay':
          await autoplay?.call(call.arguments as String?);
        case 'autoplay':
          await autoplay?.call(null);
        case 'shuffle':
          _repository?.toggleShuffle();
        case 'repeat':
          _repository?.toggleRepeat();
        case 'previous':
          await skipToPrevious();
        case 'toggle':
          await (playbackState.value.playing ? pause() : play());
        case 'next':
          await skipToNext();
        case 'exit':
          await customAction('exit');
        default:
          throw MissingPluginException(call.method);
      }
    });

    // Position updates don't change the widget. Only send visible changes.
    void publish() {
      final item = mediaItem.value;
      channel.invokeMethod<void>('update', {
        'title': item?.title,
        'artist': item?.artist,
        'art': item?.artUri?.toFilePath(windows: false),
        'playing': playbackState.value.playing,
        if (_repository != null) ...{
          'shuffle': _repository!.shuffle.value,
          'repeat': _repository!.repeat.value,
        },
      });
    }

    _repository?.shuffle.addListener(publish);
    _repository?.repeat.addListener(publish);
    mediaItem
        .map((item) => (item?.title, item?.artist, item?.artUri))
        .distinct()
        .listen((_) => publish());
    playbackState
        .map((state) => state.playing)
        .distinct()
        .listen((_) => publish());
  }

  void attach(
    PlaybackRepository repository,
    MusicPlayerService player, {
    Future<void>? ready,
  }) {
    _repository = repository;
    _ready.complete(
      ready?.catchError((Object error) {
        debugPrint('Could not restore the Android playback queue: $error');
      }),
    );
    repository.queueChanged.addListener(_publishQueue);
    _publishQueue();
    // The repository updates the index before the track, including duplicates.
    repository.currentIndex.addListener(
      () => scheduleMicrotask(_updateMetadata),
    );
    repository.currentTrack.addListener(_updateMetadata);
    repository.activeTrackDuration.addListener(_updateMetadata);
    repository.activeTrackPosition.addListener(_checkPosition);
    repository.currentAlbumCover.addListener(_updateArtwork);
    _updateArtwork();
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
            MediaControl.custom(
              androidIcon: 'drawable/ic_exit',
              label: 'Exit',
              name: 'exit',
            ),
          ],
          androidCompactActionIndices: const [0, 1, 2],
          systemActions: const {MediaAction.seek},
          processingState: switch (state.processingState) {
            // Publishing idle shuts down Android's media session. Keep it
            // available across source changes until an explicit stop.
            ProcessingState.idle when repository.currentTrack.value != null =>
              AudioProcessingState.loading,
            ProcessingState.idle => AudioProcessingState.idle,
            ProcessingState.loading => AudioProcessingState.loading,
            ProcessingState.buffering => AudioProcessingState.buffering,
            ProcessingState.ready => AudioProcessingState.ready,
            ProcessingState.completed => AudioProcessingState.completed,
          },
          playing: playing,
          queueIndex: repository.currentIndex.value,
          updatePosition: repository.activeTrackPosition.value,
        ),
      );
    });
  }

  Future<void> _updateArtwork() async {
    final repository = _repository!;
    final previous = _artwork;
    _artwork = null;
    _updateMetadata();
    final bytes = repository.currentAlbumCover.value;
    final path = repository.currentTrack.value?.path;
    if (previous != null) await _discard(previous);
    if (bytes == null || bytes.isEmpty || path == null) return;

    // Android caches bitmaps by URI, so each cover needs a distinct file.
    final file = File(
      '${Directory.systemTemp.path}/tunomize-${DateTime.now().microsecondsSinceEpoch}.art',
    );
    try {
      await file.writeAsBytes(bytes);
    } on FileSystemException {
      await _discard(file);
      return;
    }
    if (repository.currentTrack.value?.path != path ||
        repository.currentAlbumCover.value != bytes) {
      await _discard(file);
      return;
    }
    _artwork = file;
    _artworkTrack = path;
    _updateMetadata();
  }

  Future<void> _discard(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // The system can evict temporary files at any time.
    }
  }

  void _publishQueue() {
    queue.add([
      for (final track in _repository!.queue)
        MediaItem(
          id: track.path,
          title: track.title,
          artist: track.artist,
          album: track.album,
          duration: track.duration,
        ),
    ]);
    _updateMetadata();
  }

  void _updateMetadata() {
    final repository = _repository!;
    final index = repository.currentIndex.value;
    final count = queue.value.length;
    if (index != null && index >= count) return;
    final state = playbackState.value;
    if (state.queueIndex != index) {
      playbackState.add(
        state.copyWith(
          queueIndex: index,
          updatePosition: repository.activeTrackPosition.value,
        ),
      );
    }
    final track = repository.currentTrack.value;
    if (track == null) {
      mediaItem.add(null);
      return;
    }
    final duration = repository.activeTrackDuration.value;
    mediaItem.add(
      MediaItem(
        id: track.path,
        title: track.title,
        artist: track.artist,
        album: track.album,
        extras: index == null
            ? null
            : {
                'android.media.metadata.TRACK_NUMBER': index + 1,
                'android.media.metadata.NUM_TRACKS': count,
              },
        artUri: track.path == _artworkTrack ? _artwork?.uri : null,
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

  // A user-selected track can already be playing during library startup.
  Future<PlaybackRepository> _transport() async {
    if (_repository?.currentTrack.value == null) await _ready.future;
    return _repository!;
  }

  @override
  Future<void> play() async => (await _transport()).play();

  @override
  Future<void> pause() async => (await _transport()).pause();

  @override
  Future<void> seek(Duration position) async =>
      (await _transport()).seek(position);

  @override
  Future<void> skipToNext() async => (await _transport()).nextTrack();

  @override
  Future<void> skipToQueueItem(int index) async =>
      (await _transport()).playAtIndex(index);

  @override
  Future<void> skipToPrevious() async => (await _transport()).previousTrack();

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name != 'exit') return super.customAction(name, extras);
    await stop();
    await SystemNavigator.pop();
  }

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
